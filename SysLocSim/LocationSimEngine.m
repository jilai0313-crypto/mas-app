#import "LocationSimEngine.h"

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
@property (nonatomic, assign, readwrite) BOOL isSimulating;
@property (nonatomic, assign, readwrite) CLLocationCoordinate2D activeWGS84Coordinate;
@property (nonatomic, assign) CLLocationDistance activeAltitude;
@property (nonatomic, assign) CLLocationAccuracy activeAccuracy;
@property (nonatomic, assign) CLLocationDirection activeCourse;
@property (nonatomic, assign) CLLocationSpeed activeSpeed;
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

- (instancetype)init {
    self = [super init];
    if (self) {
        Class simClass = NSClassFromString(@"CLSimulationManager");
        if (simClass) {
            _simManager = [[simClass alloc] init];
        }
        _isSimulating = NO;
        _activeWGS84Coordinate = kCLLocationCoordinate2DInvalid;
        _activeAccuracy = 6.5;
    }
    return self;
}

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error {
    double acc = 5.0 + (arc4random_uniform(50) / 10.0);
    // 单点锁定/切点时强制重启 CLSimulationManager 会话，避免 iOS 17 locationd 继续重复旧静态点
    BOOL ok = [self pushLocationToDaemonWithWGS84:wgs84Coord
                                         altitude:altitude
                                         accuracy:acc
                                           course:-1.0
                                            speed:0.0
                                     forceRestart:YES
                                            error:error];
    if (ok) {
        [self startKeepAliveTimer];
    }
    return ok;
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
    double clampedAcc = (accuracy >= 3.0 && accuracy <= 25.0) ? accuracy : 6.5;
    BOOL shouldRestart = !self.isSimulating;
    if (!shouldRestart && CLLocationCoordinate2DIsValid(self.activeWGS84Coordinate)) {
        CLLocation *prev = [[CLLocation alloc] initWithLatitude:self.activeWGS84Coordinate.latitude longitude:self.activeWGS84Coordinate.longitude];
        CLLocation *next = [[CLLocation alloc] initWithLatitude:wgs84Coord.latitude longitude:wgs84Coord.longitude];
        if ([prev distanceFromLocation:next] > 80.0) {
            shouldRestart = YES;
        }
    }
    return [self pushLocationToDaemonWithWGS84:wgs84Coord
                                      altitude:altitude
                                      accuracy:clampedAcc
                                        course:course
                                         speed:speed
                                  forceRestart:shouldRestart
                                         error:error];
}

- (BOOL)pushLocationToDaemonWithWGS84:(CLLocationCoordinate2D)wgs84Coord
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

    CLLocation *loc = [[CLLocation alloc] initWithCoordinate:wgs84Coord
                                                    altitude:altitude
                                          horizontalAccuracy:accuracy
                                            verticalAccuracy:fmax(4.0, accuracy * 1.15)
                                                      course:course
                                                       speed:speed
                                                   timestamp:[NSDate date]];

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
    return YES;
}

- (void)startKeepAliveTimer {
    [self stopKeepAliveTimer];
    dispatch_queue_t q = dispatch_get_main_queue();
    self.keepAliveTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, q);
    dispatch_source_set_timer(self.keepAliveTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                              (uint64_t)(1.5 * NSEC_PER_SEC),
                              (uint64_t)(0.15 * NSEC_PER_SEC));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(self.keepAliveTimer, ^{
        if (!weakSelf || !weakSelf.isSimulating || !CLLocationCoordinate2DIsValid(weakSelf.activeWGS84Coordinate)) {
            return;
        }
        double acc = fmax(4.5, fmin(11.0, weakSelf.activeAccuracy + ((double)arc4random_uniform(10) - 4.5) * 0.1));
        [weakSelf pushLocationToDaemonWithWGS84:weakSelf.activeWGS84Coordinate
                                       altitude:weakSelf.activeAltitude
                                       accuracy:acc
                                         course:weakSelf.activeCourse
                                          speed:weakSelf.activeSpeed
                                   forceRestart:NO
                                          error:nil];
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
    if (!self.simManager) {
        Class simClass = NSClassFromString(@"CLSimulationManager");
        if (simClass) {
            self.simManager = [[simClass alloc] init];
        }
    }
    if (!self.simManager) {
        if (error) {
            *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                         code:1003
                                     userInfo:@{NSLocalizedDescriptionKey: @"无法连接 CLSimulationManager。"}];
        }
        return NO;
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
    return YES;
}

@end
