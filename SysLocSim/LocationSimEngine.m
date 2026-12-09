#import "LocationSimEngine.h"
#import "BackgroundKeepAliveManager.h"
#import <math.h>

static NSString *const kPersistedSinglePointKey = @"SysLocSim_ActiveSinglePoint_v34";

@protocol CLSimulationManagerPrivate <NSObject>
@optional
@property (assign, nonatomic) int locationDeliveryBehavior;
@property (assign, nonatomic) int locationRepeatBehavior;
- (void)stopLocationSimulation;
- (void)clearSimulatedLocations;
- (void)appendSimulatedLocation:(CLLocation *)location;
- (void)flush;
- (void)startLocationSimulation;
@end

@interface LocationSimEngine ()
@property (nonatomic, strong) id<CLSimulationManagerPrivate> simManager;
@property (nonatomic, strong) dispatch_queue_t simQueue;
@property (nonatomic, assign, readwrite) BOOL isSimulating;
@property (nonatomic, assign, readwrite) CLLocationCoordinate2D activeWGS84Coordinate;
@property (nonatomic, assign, readwrite) CLLocationDistance activeAltitude;
@property (nonatomic, assign, readwrite) CLLocationAccuracy activeAccuracy;
@property (nonatomic, assign, readwrite) LocationJitterMode activeJitterMode;
@property (nonatomic, copy, readwrite, nullable) NSString *activeLocationName;
@property (nonatomic, strong, readwrite, nullable) NSDate *lastInjectionDate;
@property (nonatomic, strong, readwrite, nullable) NSDate *lastTeleportDate;
@property (nonatomic, assign, readwrite) CLLocationCoordinate2D lastTeleportCoordinate;
@property (nonatomic, assign) CLLocationDirection activeCourse;
@property (nonatomic, assign) CLLocationSpeed activeSpeed;
@property (nonatomic, assign) double wanderPhase;
@property (nonatomic, strong, nullable) dispatch_source_t keepAliveTimer;
@end

@implementation LocationSimEngine

+ (instancetype)sharedEngine {
    static LocationSimEngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LocationSimEngine alloc] init];
    });
    return instance;
}

+ (BOOL)isCLSimulationAvailable {
    return (NSClassFromString(@"CLSimulationManager") != Nil);
}

+ (CLLocationDistance)distanceFromCoordinate:(CLLocationCoordinate2D)a
                                toCoordinate:(CLLocationCoordinate2D)b {
    if (!CLLocationCoordinate2DIsValid(a) || !CLLocationCoordinate2DIsValid(b)) return 0.0;
    CLLocation *la = [[CLLocation alloc] initWithLatitude:a.latitude longitude:a.longitude];
    CLLocation *lb = [[CLLocation alloc] initWithLatitude:b.latitude longitude:b.longitude];
    return [la distanceFromLocation:lb];
}

- (instancetype)init {
    self = [super init];
    if (self) {
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0);
        _simQueue = dispatch_queue_create("com.research.syslocsim.simqueue", attr);
        Class simClass = NSClassFromString(@"CLSimulationManager");
        if (simClass) {
            _simManager = [[simClass alloc] init];
        }
        _isSimulating = NO;
        _activeWGS84Coordinate = kCLLocationCoordinate2DInvalid;
        _lastTeleportCoordinate = kCLLocationCoordinate2DInvalid;
        _activeAltitude = 15.0;
        _activeAccuracy = 6.5;
        _activeJitterMode = LocationJitterModeMicroDrift;
        _wanderPhase = 0.0;
    }
    return self;
}

#pragma mark - 跨重启状态持久化

- (void)persistActiveState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (self.isSimulating && CLLocationCoordinate2DIsValid(self.activeWGS84Coordinate)) {
        NSDictionary *dict = @{
            @"active": @YES,
            @"lat": @(self.activeWGS84Coordinate.latitude),
            @"lon": @(self.activeWGS84Coordinate.longitude),
            @"alt": @(self.activeAltitude),
            @"acc": @(self.activeAccuracy),
            @"jitter": @(self.activeJitterMode),
            @"name": self.activeLocationName ?: @"",
            @"ts": @([[NSDate date] timeIntervalSince1970])
        };
        [ud setObject:dict forKey:kPersistedSinglePointKey];
    } else {
        [ud removeObjectForKey:kPersistedSinglePointKey];
    }
    [ud synchronize];
}

- (void)restorePersistedStateIfNeeded {
    NSDictionary *dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kPersistedSinglePointKey];
    if (!dict || ![dict[@"active"] boolValue]) return;
    double lat = [dict[@"lat"] doubleValue];
    double lon = [dict[@"lon"] doubleValue];
    CLLocationCoordinate2D coord = CLLocationCoordinate2DMake(lat, lon);
    if (!CLLocationCoordinate2DIsValid(coord)) return;

    double alt = [dict[@"alt"] doubleValue];
    double acc = [dict[@"acc"] doubleValue];
    LocationJitterMode jitter = (LocationJitterMode)[dict[@"jitter"] integerValue];
    NSString *name = dict[@"name"];
    [self startSimulationWithWGS84Coordinate:coord
                                    altitude:alt
                          horizontalAccuracy:(acc > 0 ? acc : 6.5)
                                  jitterMode:jitter
                                locationName:name.length ? name : nil
                                       error:nil];
}

#pragma mark - 定位注入接口

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                jitterMode:(LocationJitterMode)jitterMode
                              locationName:(nullable NSString *)locationName
                                     error:(NSError * _Nullable * _Nullable)error {
    double clampedAcc = (accuracy >= 3.0 && accuracy <= 50.0) ? accuracy : 6.5;
    self.activeJitterMode = jitterMode;
    self.activeLocationName = locationName;
    self.lastTeleportDate = [NSDate date];
    self.lastTeleportCoordinate = wgs84Coord;

    BOOL ok = [self pushSafeWithWGS84:wgs84Coord
                             altitude:altitude
                             accuracy:clampedAcc
                               course:-1.0
                                speed:0.0
                         forceRestart:YES
                                error:error];
    if (ok) {
        [self persistActiveState];
        [[BackgroundKeepAliveManager sharedManager] retainKeepAliveForReason:@"SinglePoint"];
        [self startKeepAliveTimer];
    }
    return ok;
}

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error {
    double acc = 5.0 + (arc4random_uniform(50) / 10.0);
    return [self startSimulationWithWGS84Coordinate:wgs84Coord
                                           altitude:altitude
                                 horizontalAccuracy:acc
                                         jitterMode:self.activeJitterMode
                                       locationName:self.activeLocationName
                                              error:error];
}

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error {
    double acc = 4.8 + (arc4random_uniform(55) / 10.0);
    return [self startSimulationWithWGS84Coordinate:wgs84Coord
                                           altitude:altitude
                                 horizontalAccuracy:acc
                                             course:course
                                              speed:speed
                                              error:error];
}

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error {
    [self stopKeepAliveTimer];
    double clampedAcc = (accuracy >= 3.0 && accuracy <= 50.0) ? accuracy : 6.5;

    BOOL shouldRestart = !self.isSimulating;
    if (!shouldRestart && CLLocationCoordinate2DIsValid(self.activeWGS84Coordinate)) {
        CLLocationDistance jump = [LocationSimEngine distanceFromCoordinate:self.activeWGS84Coordinate toCoordinate:wgs84Coord];
        if (jump > 80.0) {
            shouldRestart = YES;
        }
    }
    BOOL ok = [self pushSafeWithWGS84:wgs84Coord
                             altitude:altitude
                             accuracy:clampedAcc
                               course:course
                                speed:speed
                         forceRestart:shouldRestart
                                error:error];
    return ok;
}

- (BOOL)nudgeByEastMeters:(double)eastMeters
              northMeters:(double)northMeters
                    speed:(CLLocationSpeed)speed
                   course:(CLLocationDirection)course
                    error:(NSError * _Nullable * _Nullable)error {
    CLLocationCoordinate2D base = self.activeWGS84Coordinate;
    if (!CLLocationCoordinate2DIsValid(base)) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                         code:1004
                                     userInfo:@{NSLocalizedDescriptionKey: @"请先锁定起始位置再使用摇杆移动。"}];
        }
        return NO;
    }

    double cosLat = fmax(0.2, cos(base.latitude * M_PI / 180.0));
    double dLat = northMeters / 111320.0;
    double dLon = eastMeters / (111320.0 * cosLat);
    CLLocationCoordinate2D next = CLLocationCoordinate2DMake(base.latitude + dLat, base.longitude + dLon);

    BOOL ok = [self pushSafeWithWGS84:next
                             altitude:self.activeAltitude
                             accuracy:self.activeAccuracy
                               course:course
                                speed:speed
                         forceRestart:!self.isSimulating
                                error:error];
    if (ok) {
        [self persistActiveState];
        [[BackgroundKeepAliveManager sharedManager] retainKeepAliveForReason:@"SinglePoint"];
        if (!self.keepAliveTimer) {
            [self startKeepAliveTimer];
        }
    }
    return ok;
}

- (BOOL)pushSafeWithWGS84:(CLLocationCoordinate2D)wgs84Coord
                 altitude:(CLLocationDistance)altitude
                 accuracy:(CLLocationAccuracy)accuracy
                   course:(CLLocationDirection)course
                    speed:(CLLocationSpeed)speed
             forceRestart:(BOOL)forceRestart
                    error:(NSError * _Nullable * _Nullable)error {
    if ([NSThread isMainThread]) {
        return [self pushOnQueueWithWGS84:wgs84Coord altitude:altitude accuracy:accuracy course:course speed:speed forceRestart:forceRestart error:error];
    }
    __block BOOL ok = NO;
    __block NSError *localErr = nil;
    dispatch_sync(dispatch_get_main_queue(), ^{
        ok = [self pushOnQueueWithWGS84:wgs84Coord altitude:altitude accuracy:accuracy course:course speed:speed forceRestart:forceRestart error:&localErr];
    });
    if (error) *error = localErr;
    return ok;
}

- (BOOL)pushOnQueueWithWGS84:(CLLocationCoordinate2D)wgs84Coord
                    altitude:(CLLocationDistance)altitude
                    accuracy:(CLLocationAccuracy)accuracy
                      course:(CLLocationDirection)course
                       speed:(CLLocationSpeed)speed
                forceRestart:(BOOL)forceRestart
                       error:(NSError * _Nullable * _Nullable)error {
    if (!CLLocationCoordinate2DIsValid(wgs84Coord)) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                         code:1001
                                     userInfo:@{NSLocalizedDescriptionKey: @"坐标无效，请重新选点或检查输入格式。"}];
        }
        return NO;
    }

    if (!self.simManager) {
        Class simClass = NSClassFromString(@"CLSimulationManager");
        if (simClass) {
            self.simManager = [[simClass alloc] init];
        }
    }

    if (!self.simManager) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                         code:1002
                                     userInfo:@{NSLocalizedDescriptionKey: @"无法初始化 CLSimulationManager，请检查 CoreLocation 与 Entitlements 签名。"}];
        }
        return NO;
    }

    NSDate *now = [NSDate date];
    CLLocation *loc = [[CLLocation alloc] initWithCoordinate:wgs84Coord
                                                    altitude:altitude
                                          horizontalAccuracy:accuracy
                                            verticalAccuracy:fmax(4.0, accuracy * 1.15)
                                                      course:course
                                                       speed:speed
                                                   timestamp:now];

    BOOL needsSessionStart = (!self.isSimulating || forceRestart);
    if (needsSessionStart) {
        if ([self.simManager respondsToSelector:@selector(stopLocationSimulation)]) {
            [self.simManager stopLocationSimulation];
        }
        if ([self.simManager respondsToSelector:@selector(clearSimulatedLocations)]) {
            [self.simManager clearSimulatedLocations];
        }
        if ([self.simManager respondsToSelector:@selector(setLocationDeliveryBehavior:)]) {
            self.simManager.locationDeliveryBehavior = 2; // 立即下发
        }
        if ([self.simManager respondsToSelector:@selector(setLocationRepeatBehavior:)]) {
            self.simManager.locationRepeatBehavior = 1; // 保持最后一个位置
        }
    } else {
        if ([self.simManager respondsToSelector:@selector(clearSimulatedLocations)]) {
            [self.simManager clearSimulatedLocations];
        }
    }

    if ([self.simManager respondsToSelector:@selector(appendSimulatedLocation:)]) {
        [self.simManager appendSimulatedLocation:loc];
    }
    if ([self.simManager respondsToSelector:@selector(flush)]) {
        [self.simManager flush];
    }
    if (needsSessionStart && [self.simManager respondsToSelector:@selector(startLocationSimulation)]) {
        [self.simManager startLocationSimulation];
        if ([self.simManager respondsToSelector:@selector(flush)]) {
            [self.simManager flush];
        }
    }

    self.isSimulating = YES;
    self.activeWGS84Coordinate = wgs84Coord;
    self.activeAltitude = altitude;
    self.activeAccuracy = accuracy;
    self.activeCourse = course;
    self.activeSpeed = speed;
    self.lastInjectionDate = now;
    return YES;
}

- (void)startKeepAliveTimer {
    [self stopKeepAliveTimer];
    self.keepAliveTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(self.keepAliveTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                              (uint64_t)(1.2 * NSEC_PER_SEC),
                              (uint64_t)(0.15 * NSEC_PER_SEC));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(self.keepAliveTimer, ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.isSimulating || !CLLocationCoordinate2DIsValid(strongSelf.activeWGS84Coordinate)) {
            return;
        }
        CLLocationCoordinate2D base = strongSelf.activeWGS84Coordinate;
        CLLocationCoordinate2D target = base;
        double acc = strongSelf.activeAccuracy;
        CLLocationSpeed spd = strongSelf.activeSpeed;
        CLLocationDirection crs = strongSelf.activeCourse;

        if (strongSelf.activeJitterMode == LocationJitterModeMicroDrift) {
            // ±0.5m 真实 GPS 微抖动 + 鲜活时间戳，突破腾讯/微信定位 SDK 的 distanceFilter 静止去重
            double dLat = (((double)arc4random_uniform(1000) / 1000.0) - 0.5) * 0.000008;
            double dLon = (((double)arc4random_uniform(1000) / 1000.0) - 0.5) * 0.000008;
            target = CLLocationCoordinate2DMake(base.latitude + dLat, base.longitude + dLon);
            acc = fmax(4.0, fmin(15.0, acc + ((double)arc4random_uniform(10) - 4.5) * 0.15));
        } else if (strongSelf.activeJitterMode == LocationJitterModeWalkingWander) {
            // 3~8m 自然徘徊漫步轨迹
            strongSelf.wanderPhase += 0.35 + ((double)arc4random_uniform(20) / 100.0);
            double radiusMeters = 3.0 + 3.5 * (0.5 + 0.5 * sin(strongSelf.wanderPhase * 0.37));
            double northM = radiusMeters * cos(strongSelf.wanderPhase);
            double eastM  = radiusMeters * sin(strongSelf.wanderPhase);
            double cosLat = fmax(0.2, cos(base.latitude * M_PI / 180.0));
            target = CLLocationCoordinate2DMake(base.latitude + northM / 111320.0,
                                                base.longitude + eastM / (111320.0 * cosLat));
            spd = 1.1;
            crs = fmod((strongSelf.wanderPhase * 180.0 / M_PI) + 90.0, 360.0);
            acc = fmax(4.5, fmin(12.0, acc + ((double)arc4random_uniform(10) - 4.5) * 0.18));
        }

        [strongSelf pushOnQueueWithWGS84:target
                                altitude:strongSelf.activeAltitude
                                accuracy:acc
                                  course:crs
                                   speed:spd
                            forceRestart:NO
                                   error:nil];
        // 保持锚点不漂移
        strongSelf.activeWGS84Coordinate = base;
    });
    dispatch_resume(self.keepAliveTimer);
}

- (void)stopKeepAliveTimer {
    if (self.keepAliveTimer) {
        dispatch_source_cancel(self.keepAliveTimer);
        self.keepAliveTimer = nil;
    }
}

- (BOOL)stopSimulationWithError:(NSError * _Nullable * _Nullable)error {
    [self stopKeepAliveTimer];
    [[BackgroundKeepAliveManager sharedManager] releaseKeepAliveForReason:@"SinglePoint"];

    __block BOOL ok = NO;
    __block NSError *localErr = nil;
    dispatch_block_t stopBlk = ^{
        if (!self.simManager) {
            Class simClass = NSClassFromString(@"CLSimulationManager");
            if (simClass) {
                self.simManager = [[simClass alloc] init];
            }
        }
        if (!self.simManager) {
            localErr = [NSError errorWithDomain:@"com.research.syslocsim"
                                           code:1003
                                       userInfo:@{NSLocalizedDescriptionKey: @"无法连接 CLSimulationManager。"}];
            ok = NO;
            return;
        }
        if ([self.simManager respondsToSelector:@selector(stopLocationSimulation)]) {
            [self.simManager stopLocationSimulation];
        }
        if ([self.simManager respondsToSelector:@selector(clearSimulatedLocations)]) {
            [self.simManager clearSimulatedLocations];
        }
        if ([self.simManager respondsToSelector:@selector(flush)]) {
            [self.simManager flush];
        }
        self.isSimulating = NO;
        self.activeWGS84Coordinate = kCLLocationCoordinate2DInvalid;
        self.activeLocationName = nil;
        ok = YES;
    };
    if ([NSThread isMainThread]) {
        stopBlk();
    } else {
        dispatch_sync(dispatch_get_main_queue(), stopBlk);
    }
    if (error) *error = localErr;
    [self persistActiveState];
    return ok;
}

@end
