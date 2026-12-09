#import "LocationSimEngine.h"
#import "BackgroundKeepAliveManager.h"
#import <math.h>

static NSString *const kPersistedSinglePointKey = @"SysLocSim_ActiveSinglePoint_v34";

@protocol CLSimulationManagerPrivate <NSObject>
@optional
@property (assign, nonatomic) int locationDeliveryBehavior;
@property (assign, nonatomic) int locationRepeatBehavior;
@property (assign, nonatomic) double locationInterval;
- (void)stopLocationSimulation;
- (void)clearSimulatedLocations;
- (void)appendSimulatedLocation:(CLLocation *)location;
- (void)flush;
- (void)startLocationSimulation;
@end

/// 动态兼容 iOS 13.4+ / iOS 15+ CLLocation 完整构造器（老版 Kali SDK 亦可零警告编译，ARC 自动管理 init 引用计数）
@protocol SysLocSourceInfoCompat <NSObject>
- (instancetype)initWithSoftwareSimulationState:(BOOL)isSoftware
                      andExternalAccessoryState:(BOOL)isAccessory;
@end

@protocol SysLocCLLocationCompat <NSObject>
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(CLLocationDistance)altitude
                horizontalAccuracy:(CLLocationAccuracy)hAccuracy
                  verticalAccuracy:(CLLocationAccuracy)vAccuracy
                            course:(CLLocationDirection)course
                    courseAccuracy:(double)courseAccuracy
                             speed:(CLLocationSpeed)speed
                     speedAccuracy:(double)speedAccuracy
                         timestamp:(NSDate *)timestamp
                 sourceInformation:(nullable id)sourceInfo;
- (instancetype)initWithCoordinate:(CLLocationCoordinate2D)coordinate
                          altitude:(CLLocationDistance)altitude
                horizontalAccuracy:(CLLocationAccuracy)hAccuracy
                  verticalAccuracy:(CLLocationAccuracy)vAccuracy
                            course:(CLLocationDirection)course
                    courseAccuracy:(double)courseAccuracy
                             speed:(CLLocationSpeed)speed
                     speedAccuracy:(double)speedAccuracy
                         timestamp:(NSDate *)timestamp;
@end

@interface LocationSimEngine ()
@property (nonatomic, strong) id<CLSimulationManagerPrivate> simManager;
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
@property (nonatomic, assign) double microDriftPhase;
@property (nonatomic, assign) CFAbsoluteTime lastNudgeTimestamp;
@property (nonatomic, assign) uint64_t heartbeatTickCount;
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
        Class simClass = NSClassFromString(@"CLSimulationManager");
        if (simClass) {
            _simManager = [[simClass alloc] init];
        }
        _isSimulating = NO;
        _activeWGS84Coordinate = kCLLocationCoordinate2DInvalid;
        _lastTeleportCoordinate = kCLLocationCoordinate2DInvalid;
        _activeAltitude = 15.0;
        _activeAccuracy = 6.5;
        _activeCourse = -1.0;
        _activeSpeed = 0.0;
        _activeJitterMode = LocationJitterModeMicroDrift;
        _wanderPhase = 0.0;
        _microDriftPhase = 0.0;
        _lastNudgeTimestamp = 0.0;
        _heartbeatTickCount = 0;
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

#pragma mark - 构造完备 GNSS 特征的 CLLocation

- (CLLocation *)buildGNSSLocationWithCoordinate:(CLLocationCoordinate2D)coord
                                       altitude:(CLLocationDistance)altitude
                             horizontalAccuracy:(CLLocationAccuracy)hAcc
                                         course:(CLLocationDirection)course
                                          speed:(CLLocationSpeed)speed
                                      timestamp:(NSDate *)timestamp {
<<<<<<< HEAD
    // 严格对齐 Kali 实测验证通过的标准 CLLocation 构造方式，保持 GPS 级精度 (<16m 且 verticalAccuracy > 0)
=======
    // 严格保持 GPS 级水平/垂直精度（<20m 且 verticalAccuracy > 0），防止腾讯 LBS 误判为粗粒度基站/Wi-Fi 定位而触发回退
>>>>>>> 6bd254300c6e5c23f3b8321078a0d495e2872299
    double safeHAcc = fmax(3.2, fmin(16.0, hAcc));
    double safeVAcc = fmax(3.0, fmin(12.0, safeHAcc * 0.85));
    double safeSpeed = (speed >= 0.0) ? speed : 0.0;
    double safeCourse = (course >= 0.0 && course <= 360.0) ? course : -1.0;
<<<<<<< HEAD
=======
    double courseAcc = (safeCourse >= 0.0) ? 10.0 : -1.0;
    double speedAcc = 0.35;

    static BOOL sCheckedSelectors = NO;
    static BOOL sHasInitWithSource = NO;
    static BOOL sHasInitWithAcc = NO;
    static Class sSourceInfoClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        SEL srcInitSel = NSSelectorFromString(@"initWithSoftwareSimulationState:andExternalAccessoryState:");
        Class cls = NSClassFromString(@"CLLocationSourceInformation");
        if (cls && [cls instancesRespondToSelector:srcInitSel]) {
            sSourceInfoClass = cls;
        }
        SEL locSrcSel = NSSelectorFromString(@"initWithCoordinate:altitude:horizontalAccuracy:verticalAccuracy:course:courseAccuracy:speed:speedAccuracy:timestamp:sourceInformation:");
        SEL locAccSel = NSSelectorFromString(@"initWithCoordinate:altitude:horizontalAccuracy:verticalAccuracy:course:courseAccuracy:speed:speedAccuracy:timestamp:");
        sHasInitWithSource = [CLLocation instancesRespondToSelector:locSrcSel];
        sHasInitWithAcc = [CLLocation instancesRespondToSelector:locAccSel];
        sCheckedSelectors = YES;
    });
    (void)sCheckedSelectors;

    if (sHasInitWithSource && sSourceInfoClass) {
        id srcInfo = [(id<SysLocSourceInfoCompat>)[sSourceInfoClass alloc] initWithSoftwareSimulationState:NO
                                                                                 andExternalAccessoryState:NO];
        return (CLLocation *)[(id<SysLocCLLocationCompat>)[CLLocation alloc] initWithCoordinate:coord
                                                                                       altitude:altitude
                                                                             horizontalAccuracy:safeHAcc
                                                                               verticalAccuracy:safeVAcc
                                                                                         course:safeCourse
                                                                                 courseAccuracy:courseAcc
                                                                                          speed:safeSpeed
                                                                                  speedAccuracy:speedAcc
                                                                                      timestamp:timestamp
                                                                              sourceInformation:srcInfo];
    }

    if (sHasInitWithAcc) {
        return (CLLocation *)[(id<SysLocCLLocationCompat>)[CLLocation alloc] initWithCoordinate:coord
                                                                                       altitude:altitude
                                                                             horizontalAccuracy:safeHAcc
                                                                               verticalAccuracy:safeVAcc
                                                                                         course:safeCourse
                                                                                 courseAccuracy:courseAcc
                                                                                          speed:safeSpeed
                                                                                  speedAccuracy:speedAcc
                                                                                      timestamp:timestamp];
    }
>>>>>>> 6bd254300c6e5c23f3b8321078a0d495e2872299

    return [[CLLocation alloc] initWithCoordinate:coord
                                         altitude:altitude
                               horizontalAccuracy:safeHAcc
                                 verticalAccuracy:safeVAcc
                                           course:safeCourse
                                            speed:safeSpeed
                                        timestamp:timestamp];
}

#pragma mark - 定位注入接口

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                jitterMode:(LocationJitterMode)jitterMode
                              locationName:(nullable NSString *)locationName
                                     error:(NSError * _Nullable * _Nullable)error {
    double clampedAcc = (accuracy >= 3.0 && accuracy <= 20.0) ? accuracy : 6.2;
    self.activeJitterMode = jitterMode;
    self.activeLocationName = locationName;
    self.lastTeleportDate = [NSDate date];
    self.lastTeleportCoordinate = wgs84Coord;
    self.lastNudgeTimestamp = 0.0;
    self.activeCourse = -1.0;
    self.activeSpeed = 0.0;

    // 先同步激活后台音频保活，确保用户锁点后立刻上滑切去微信时绝不被挂起
    [[BackgroundKeepAliveManager sharedManager] retainKeepAliveForReason:@"SinglePoint"];

    BOOL ok = [self pushSafeWithWGS84:wgs84Coord
                             altitude:altitude
                             accuracy:clampedAcc
                               course:-1.0
                                speed:0.0
                                error:error];
    if (ok) {
        [self persistActiveState];
        [self scheduleLockBurstPulsesForAnchor:wgs84Coord altitude:altitude accuracy:clampedAcc];
        [self startKeepAliveTimer];
    }
    return ok;
}

/// 锁点瞬时 3 连发收敛脉冲（0s / +0.18s / +0.36s），快速冲刷腾讯 LBS SDK 卡尔曼滤波与旧缓存
- (void)scheduleLockBurstPulsesForAnchor:(CLLocationCoordinate2D)anchor
                                altitude:(CLLocationDistance)altitude
                                accuracy:(CLLocationAccuracy)accuracy {
    __weak typeof(self) weakSelf = self;
    NSArray<NSNumber *> *delays = @[@0.18, @0.36];
    for (NSNumber *d in delays) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(d.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.isSimulating) return;
            if ([LocationSimEngine distanceFromCoordinate:strongSelf.activeWGS84Coordinate toCoordinate:anchor] > 2.0) {
                return;
            }
            double slightAcc = fmax(3.8, fmin(12.0, accuracy + (((double)arc4random_uniform(10) - 5.0) * 0.08)));
            [strongSelf pushOnMainWithWGS84:anchor
                                   altitude:altitude
                                   accuracy:slightAcc
                                     course:-1.0
                                      speed:0.0
                             preserveAnchor:YES
                                anchorCoord:anchor
                                      error:nil];
        });
    }
}

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error {
    double acc = 4.8 + (arc4random_uniform(35) / 10.0);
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
    double acc = 4.6 + (arc4random_uniform(40) / 10.0);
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
    double clampedAcc = (accuracy >= 3.0 && accuracy <= 20.0) ? accuracy : 6.2;
    return [self pushSafeWithWGS84:wgs84Coord
                          altitude:altitude
                          accuracy:clampedAcc
                            course:course
                             speed:speed
                             error:error];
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

    self.lastNudgeTimestamp = CFAbsoluteTimeGetCurrent();
    [[BackgroundKeepAliveManager sharedManager] retainKeepAliveForReason:@"SinglePoint"];

    BOOL ok = [self pushSafeWithWGS84:next
                             altitude:self.activeAltitude
                             accuracy:self.activeAccuracy
                               course:course
                                speed:speed
                                error:error];
    if (ok) {
        [self persistActiveState];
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
                    error:(NSError * _Nullable * _Nullable)error {
    if ([NSThread isMainThread]) {
        return [self pushOnMainWithWGS84:wgs84Coord
                                altitude:altitude
                                accuracy:accuracy
                                  course:course
                                   speed:speed
                          preserveAnchor:NO
                             anchorCoord:wgs84Coord
                                   error:error];
    }
    __block BOOL ok = NO;
    __block NSError *localErr = nil;
    dispatch_sync(dispatch_get_main_queue(), ^{
        ok = [self pushOnMainWithWGS84:wgs84Coord
                              altitude:altitude
                              accuracy:accuracy
                                course:course
                                 speed:speed
                        preserveAnchor:NO
                           anchorCoord:wgs84Coord
                                 error:&localErr];
    });
    if (error) *error = localErr;
    return ok;
}

- (BOOL)pushOnMainWithWGS84:(CLLocationCoordinate2D)wgs84Coord
                   altitude:(CLLocationDistance)altitude
                   accuracy:(CLLocationAccuracy)accuracy
                     course:(CLLocationDirection)course
                      speed:(CLLocationSpeed)speed
             preserveAnchor:(BOOL)preserveAnchor
                anchorCoord:(CLLocationCoordinate2D)anchorCoord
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
    CLLocation *loc = [self buildGNSSLocationWithCoordinate:wgs84Coord
                                                   altitude:altitude
                                         horizontalAccuracy:accuracy
                                                     course:course
                                                      speed:speed
                                                  timestamp:now];

    // 关键修复：切点/续推期间绝不调用 stopLocationSimulation（防止真实 Wi-Fi/基站坐标乘隙漏入微信），
    // 且每次 clear + append 后必须配对调用 startLocationSimulation + flush，强制 iOS 17 locationd 即刻向新订阅客户端广播鲜活 GPS 点
    if ([self.simManager respondsToSelector:@selector(setLocationDeliveryBehavior:)]) {
        self.simManager.locationDeliveryBehavior = 2; // Immediate
    }
    if ([self.simManager respondsToSelector:@selector(setLocationRepeatBehavior:)]) {
        self.simManager.locationRepeatBehavior = 1;   // Repeat last
    }
    if ([self.simManager respondsToSelector:@selector(setLocationInterval:)]) {
        self.simManager.locationInterval = 0.5;
    }
    if ([self.simManager respondsToSelector:@selector(clearSimulatedLocations)]) {
        [self.simManager clearSimulatedLocations];
    }
    if ([self.simManager respondsToSelector:@selector(appendSimulatedLocation:)]) {
        [self.simManager appendSimulatedLocation:loc];
    }
    if ([self.simManager respondsToSelector:@selector(flush)]) {
        [self.simManager flush];
    }
    if ([self.simManager respondsToSelector:@selector(startLocationSimulation)]) {
        [self.simManager startLocationSimulation];
    }
    if ([self.simManager respondsToSelector:@selector(flush)]) {
        [self.simManager flush];
    }

    self.isSimulating = YES;
    self.activeWGS84Coordinate = preserveAnchor ? anchorCoord : wgs84Coord;
    self.activeAltitude = altitude;
    if (!preserveAnchor) {
        self.activeAccuracy = accuracy;
        self.activeCourse = course;
        self.activeSpeed = speed;
    }
    self.lastInjectionDate = now;
    return YES;
}

- (void)startKeepAliveTimer {
    [self stopKeepAliveTimer];
    self.heartbeatTickCount = 0;
    // 0.6s (~1.67 Hz) 拟真 GNSS 硬件帧率持续推送，确保微信 1.5s 短窗口采样期内必收到 2~3 帧鲜活 GPS
    self.keepAliveTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(self.keepAliveTimer,
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.60 * NSEC_PER_SEC)),
                              (uint64_t)(0.60 * NSEC_PER_SEC),
                              (uint64_t)(0.03 * NSEC_PER_SEC));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(self.keepAliveTimer, ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || !strongSelf.isSimulating || !CLLocationCoordinate2DIsValid(strongSelf.activeWGS84Coordinate)) {
            return;
        }

        strongSelf.heartbeatTickCount++;
        if ((strongSelf.heartbeatTickCount % 4) == 0) {
            [[BackgroundKeepAliveManager sharedManager] ensureKeepAliveActive];
        }

        // 若正在拖动虚拟摇杆（0.8s 内有主动步进），不覆盖摇杆实时速度与航向
        if ((CFAbsoluteTimeGetCurrent() - strongSelf.lastNudgeTimestamp) < 0.80) {
            return;
        }
        // 松开摇杆后自动归零静止速度与航向，消除“站在原地但 speed>0”的异常动力学特征
        strongSelf.activeSpeed = 0.0;
        strongSelf.activeCourse = -1.0;

        CLLocationCoordinate2D base = strongSelf.activeWGS84Coordinate;
        CLLocationCoordinate2D target = base;
        double acc = strongSelf.activeAccuracy;
        CLLocationSpeed spd = 0.0;
        CLLocationDirection crs = -1.0;

        if (strongSelf.activeJitterMode == LocationJitterModeMicroDrift) {
            // 连续平滑载波相位微漂（半径 0.20~0.48m），避免无关联瞬移跳点，同时突破腾讯 LBS 静止缓存去重
            strongSelf.microDriftPhase += 0.38 + ((double)arc4random_uniform(12) / 100.0);
            double radiusM = 0.22 + 0.24 * (0.5 + 0.5 * sin(strongSelf.microDriftPhase * 0.43));
            double northM = radiusM * cos(strongSelf.microDriftPhase);
            double eastM  = radiusM * sin(strongSelf.microDriftPhase);
            double cosLat = fmax(0.2, cos(base.latitude * M_PI / 180.0));
            target = CLLocationCoordinate2DMake(base.latitude + northM / 111320.0,
                                                base.longitude + eastM / (111320.0 * cosLat));
            spd = 0.08;
            acc = fmax(4.0, fmin(11.5, acc + ((double)arc4random_uniform(10) - 4.5) * 0.12));
        } else if (strongSelf.activeJitterMode == LocationJitterModeWalkingWander) {
            // 3~7m 自然徘徊漫步轨迹
            strongSelf.wanderPhase += 0.22 + ((double)arc4random_uniform(12) / 100.0);
            double radiusMeters = 3.0 + 3.2 * (0.5 + 0.5 * sin(strongSelf.wanderPhase * 0.37));
            double northM = radiusMeters * cos(strongSelf.wanderPhase);
            double eastM  = radiusMeters * sin(strongSelf.wanderPhase);
            double cosLat = fmax(0.2, cos(base.latitude * M_PI / 180.0));
            target = CLLocationCoordinate2DMake(base.latitude + northM / 111320.0,
                                                base.longitude + eastM / (111320.0 * cosLat));
            spd = 1.05;
            crs = fmod((strongSelf.wanderPhase * 180.0 / M_PI) + 90.0, 360.0);
            acc = fmax(4.5, fmin(11.0, acc + ((double)arc4random_uniform(10) - 4.5) * 0.15));
        } else {
            acc = fmax(4.0, fmin(10.0, acc + ((double)arc4random_uniform(10) - 4.5) * 0.06));
        }

        [strongSelf pushOnMainWithWGS84:target
                               altitude:strongSelf.activeAltitude
                               accuracy:acc
                                 course:crs
                                  speed:spd
                         preserveAnchor:YES
                            anchorCoord:base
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
        self.activeSpeed = 0.0;
        self.activeCourse = -1.0;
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
