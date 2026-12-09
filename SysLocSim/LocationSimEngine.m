#import "LocationSimEngine.h"
#import <AVFoundation/AVFoundation.h>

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
@property (nonatomic, strong, nullable) AVAudioPlayer *bgSilentPlayer;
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

#pragma mark - 后台静音保活（确保切去微信/腾讯地图时仍持续刷新鲜活时间戳）

- (NSData *)makeSilentWavData {
    uint32_t sampleRate = 8000;
    uint16_t numChannels = 1;
    uint16_t bitsPerSample = 16;
    uint32_t dataSize = sampleRate * numChannels * (bitsPerSample / 8);
    uint32_t chunkSize = 36 + dataSize;
    uint32_t byteRate = sampleRate * numChannels * (bitsPerSample / 8);
    uint16_t blockAlign = numChannels * (bitsPerSample / 8);

    NSMutableData *wav = [NSMutableData dataWithCapacity:(44 + dataSize)];
    [wav appendBytes:"RIFF" length:4];
    [wav appendBytes:&chunkSize length:4];
    [wav appendBytes:"WAVEfmt " length:8];
    uint32_t subchunk1Size = 16;
    uint16_t audioFormat = 1;
    [wav appendBytes:&subchunk1Size length:4];
    [wav appendBytes:&audioFormat length:2];
    [wav appendBytes:&numChannels length:2];
    [wav appendBytes:&sampleRate length:4];
    [wav appendBytes:&byteRate length:4];
    [wav appendBytes:&blockAlign length:2];
    [wav appendBytes:&bitsPerSample length:2];
    [wav appendBytes:"data" length:4];
    [wav appendBytes:&dataSize length:4];
    [wav increaseLengthBy:dataSize];
    return wav;
}

- (void)startBackgroundAudioKeepAlive {
    if (self.bgSilentPlayer && self.bgSilentPlayer.isPlaying) return;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
             withOptions:AVAudioSessionCategoryOptionMixWithOthers
                   error:nil];
    [session setActive:YES error:nil];

    NSError *err = nil;
    self.bgSilentPlayer = [[AVAudioPlayer alloc] initWithData:[self makeSilentWavData] error:&err];
    if (self.bgSilentPlayer && !err) {
        self.bgSilentPlayer.numberOfLoops = -1;
        self.bgSilentPlayer.volume = 0.0f;
        [self.bgSilentPlayer prepareToPlay];
        [self.bgSilentPlayer play];
    }
}

- (void)stopBackgroundAudioKeepAlive {
    if (self.bgSilentPlayer) {
        [self.bgSilentPlayer stop];
        self.bgSilentPlayer = nil;
    }
}

#pragma mark - 定位注入接口

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error {
    double acc = 5.0 + (arc4random_uniform(50) / 10.0);
    BOOL ok = [self pushLocationToDaemonWithWGS84:wgs84Coord
                                         altitude:altitude
                                         accuracy:acc
                                           course:-1.0
                                            speed:0.0
                                     forceRestart:YES
                                            error:error];
    if (ok) {
        [self startBackgroundAudioKeepAlive];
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
                              dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                              (uint64_t)(1.2 * NSEC_PER_SEC),
                              (uint64_t)(0.15 * NSEC_PER_SEC));
    __weak typeof(self) weakSelf = self;
    dispatch_source_set_event_handler(self.keepAliveTimer, ^{
        if (!weakSelf || !weakSelf.isSimulating || !CLLocationCoordinate2DIsValid(weakSelf.activeWGS84Coordinate)) {
            return;
        }
        // ±0.5m 真实 GPS 微抖动 + 鲜活时间戳，突破腾讯/微信定位 SDK 的 distanceFilter 静止去重
        double dLat = (((double)arc4random_uniform(1000) / 1000.0) - 0.5) * 0.000008;
        double dLon = (((double)arc4random_uniform(1000) / 1000.0) - 0.5) * 0.000008;
        CLLocationCoordinate2D base = weakSelf.activeWGS84Coordinate;
        CLLocationCoordinate2D jittered = CLLocationCoordinate2DMake(base.latitude + dLat, base.longitude + dLon);
        double acc = fmax(4.5, fmin(10.5, weakSelf.activeAccuracy + ((double)arc4random_uniform(10) - 4.5) * 0.15));
        [weakSelf pushLocationToDaemonWithWGS84:jittered
                                       altitude:weakSelf.activeAltitude
                                       accuracy:acc
                                         course:weakSelf.activeCourse
                                          speed:weakSelf.activeSpeed
                                   forceRestart:NO
                                          error:nil];
        // 保持锚点不漂移
        weakSelf.activeWGS84Coordinate = base;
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
    [self stopBackgroundAudioKeepAlive];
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
