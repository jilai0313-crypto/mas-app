#import "RouteSimEngine.h"
#import "CoordTransform.h"
#import "LocationSimEngine.h"
#import "SimStorageManager.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static const double kMetersPerDegLat = 111320.0;
static const NSUInteger kMaxTrailPoints = 2400;

@interface RouteSimEngine ()
@property (nonatomic, copy) NSArray<NSValue *> *routeCoords;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *cumulativeDistances;
@property (nonatomic, assign) CLLocationDistance totalDistance;
@property (nonatomic, assign) CLLocationDistance lapTraveledDistance;
@property (nonatomic, assign, readwrite) CLLocationDistance cumulativeDistance;
@property (nonatomic, assign, readwrite) NSTimeInterval elapsedSeconds;
@property (nonatomic, assign) BOOL movingForward;
@property (nonatomic, assign, readwrite) BOOL isRunning;
@property (nonatomic, assign, readwrite) BOOL isPaused;
@property (nonatomic, assign, readwrite) NSInteger currentLap;

@property (nonatomic, assign, readwrite) double currentCadenceSPM;
@property (nonatomic, assign, readwrite) double currentStrideMeters;
@property (nonatomic, assign, readwrite) NSInteger totalSimulatedSteps;
@property (nonatomic, assign) double fractionalSteps;

@property (nonatomic, assign) double currentSpeed;
@property (nonatomic, assign) double microJitterEast;
@property (nonatomic, assign) double microJitterNorth;
@property (nonatomic, assign) double currentAltitude;
@property (nonatomic, assign) double currentAccuracy;
@property (nonatomic, assign) NSInteger trafficStopCountdown;
@property (nonatomic, assign) double distanceSinceLastStop;
@property (nonatomic, copy) NSString *phaseStatus;

// v3.0 每次开跑 & 每圈独立变异参数
@property (nonatomic, assign) double runStartOffsetMeters;
@property (nonatomic, assign) BOOL hasPreparedStartOffset;
@property (nonatomic, assign) double runFormFactor;
@property (nonatomic, assign) double lapPaceFactor;
@property (nonatomic, assign) double lapLaneBias;
@property (nonatomic, assign) double wavePhase1;
@property (nonatomic, assign) double wavePhase2;
@property (nonatomic, assign) double wavePhase3;
@property (nonatomic, assign) double waveAmp1;
@property (nonatomic, assign) double waveAmp2;
@property (nonatomic, assign) double waveAmp3;
@property (nonatomic, assign) double speedWavePhase;
@property (nonatomic, assign) double prevLapEndLateralMeters;
@property (nonatomic, assign) double lastAppliedLateralMeters;
@property (nonatomic, assign) CLLocationCoordinate2D lastEmittedMapCoord;
@property (nonatomic, assign) BOOL hasLastEmittedCoord;
@property (nonatomic, strong) NSMutableArray<NSValue *> *actualTrailCoords;

// 精准墙钟计时、断点快照与后台静音保活
@property (nonatomic, assign) uint64_t runGeneration;
@property (nonatomic, assign) CFTimeInterval lastTickMediaTime;
@property (nonatomic, assign) CFTimeInterval lastCheckpointSaveTime;
@property (nonatomic, strong, nullable) AVAudioPlayer *silentPlayer;
@end

@implementation RouteSimEngine

+ (instancetype)sharedEngine {
    static RouteSimEngine *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[RouteSimEngine alloc] init];
    });
    return instance;
}

+ (NSString *)displayNameForProfile:(RunnerProfileType)profile {
    switch (profile) {
        case RunnerProfileYoungMale:   return @"青年男性";
        case RunnerProfileYoungFemale: return @"青年女性";
        case RunnerProfileMiddleAge:   return @"中年跑者";
        case RunnerProfileSenior:      return @"长者健走";
    }
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _transportMode = RouteTransportModeRun;
        _runnerProfile = RunnerProfileYoungMale;
        _closedLoopEnabled = YES;
        _targetLaps = 50;
        _trafficStopEnabled = YES;
        _convertGCJ02ToWGS84 = YES;
        _organicVariationEnabled = YES;
        _randomizeStartPointEnabled = YES;
        _maxLateralDriftMeters = 2.4;
        _movingForward = YES;
        _currentLap = 1;
        _currentAltitude = 18.0;
        _currentAccuracy = 6.2;
        _phaseStatus = @"待机";
        _actualTrailCoords = [NSMutableArray array];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(handleAppWillResignActive)
                                                     name:UIApplicationWillResignActiveNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self stopSilentAudioKeepAlive];
}

- (void)handleAppWillResignActive {
    if (self.isRunning) {
        [self saveCheckpointNow];
    }
}

#pragma mark - 可选后台静音保活（不打断音乐与运动 App 语音播报）

- (NSData *)makeSilentWavData {
    // 1 秒 8000Hz 16-bit 单声道全零 PCM WAV（约 16KB 内存）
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
    [wav increaseLengthBy:dataSize]; // 全零静音采样
    return wav;
}

- (void)startSilentAudioKeepAliveIfNeeded {
    if (!self.backgroundKeepAliveEnabled) {
        [self stopSilentAudioKeepAlive];
        return;
    }
    if (self.silentPlayer && self.silentPlayer.isPlaying) return;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
             withOptions:AVAudioSessionCategoryOptionMixWithOthers
                   error:nil];
    [session setActive:YES error:nil];

    NSError *err = nil;
    self.silentPlayer = [[AVAudioPlayer alloc] initWithData:[self makeSilentWavData] error:&err];
    if (self.silentPlayer && !err) {
        self.silentPlayer.numberOfLoops = -1;
        self.silentPlayer.volume = 0.0f;
        [self.silentPlayer prepareToPlay];
        [self.silentPlayer play];
    }
}

- (void)stopSilentAudioKeepAlive {
    if (self.silentPlayer) {
        [self.silentPlayer stop];
        self.silentPlayer = nil;
    }
}

- (void)setBackgroundKeepAliveEnabled:(BOOL)backgroundKeepAliveEnabled {
    _backgroundKeepAliveEnabled = backgroundKeepAliveEnabled;
    if (self.isRunning && !self.isPaused) {
        if (backgroundKeepAliveEnabled) {
            [self startSilentAudioKeepAliveIfNeeded];
        } else {
            [self stopSilentAudioKeepAlive];
        }
    }
}

#pragma mark - 400m 标准跑道生成

+ (NSArray<NSValue *> *)generateStandard400mTrackAroundCenter:(CLLocationCoordinate2D)center
                                               bearingDegrees:(double)bearingDeg {
    double halfStraight = 42.195;
    double radius = 36.5;
    double thetaRad = bearingDeg * M_PI / 180.0;
    double cosT = cos(thetaRad);
    double sinT = sin(thetaRad);

    double metersPerDegLon = kMetersPerDegLat * cos(center.latitude * M_PI / 180.0);

    NSMutableArray<NSValue *> *points = [NSMutableArray array];
    void (^addLocalPoint)(double, double) = ^(double xEast, double yNorth) {
        double rx = xEast * cosT + yNorth * sinT;
        double ry = -xEast * sinT + yNorth * cosT;
        double lat = center.latitude + (ry / kMetersPerDegLat);
        double lon = center.longitude + (rx / metersPerDegLon);
        [points addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake(lat, lon)]];
    };

    int straightSteps = 14;
    int curveSteps = 28;
    for (int i = 0; i < straightSteps; i++) {
        double y = -halfStraight + (2.0 * halfStraight) * ((double)i / straightSteps);
        addLocalPoint(radius, y);
    }
    for (int i = 0; i < curveSteps; i++) {
        double a = M_PI * ((double)i / curveSteps);
        addLocalPoint(radius * cos(a), halfStraight + radius * sin(a));
    }
    for (int i = 0; i < straightSteps; i++) {
        double y = halfStraight - (2.0 * halfStraight) * ((double)i / straightSteps);
        addLocalPoint(-radius, y);
    }
    for (int i = 0; i <= curveSteps; i++) {
        double a = M_PI + M_PI * ((double)i / curveSteps);
        addLocalPoint(radius * cos(a), -halfStraight + radius * sin(a));
    }
    return [points copy];
}

#pragma mark - 随机数与几何工具

- (double)randomUniformBetween:(double)minVal and:(double)maxVal {
    return minVal + ((double)arc4random() / (double)UINT32_MAX) * (maxVal - minVal);
}

- (void)buildRouteMetricsFromCoordinates:(NSArray<NSValue *> *)mapCoordinates {
    NSMutableArray<NSValue *> *coords = [mapCoordinates mutableCopy];
    if (self.closedLoopEnabled && coords.count >= 3) {
        CLLocationCoordinate2D first = [coords.firstObject MKCoordinateValue];
        CLLocationCoordinate2D last = [coords.lastObject MKCoordinateValue];
        CLLocation *lFirst = [[CLLocation alloc] initWithLatitude:first.latitude longitude:first.longitude];
        CLLocation *lLast = [[CLLocation alloc] initWithLatitude:last.latitude longitude:last.longitude];
        if ([lFirst distanceFromLocation:lLast] > 3.0) {
            [coords addObject:coords.firstObject];
        }
    }

    self.routeCoords = [coords copy];
    self.cumulativeDistances = [NSMutableArray arrayWithCapacity:self.routeCoords.count];
    [self.cumulativeDistances addObject:@(0.0)];

    CLLocationDistance acc = 0.0;
    for (NSUInteger i = 1; i < self.routeCoords.count; i++) {
        CLLocationCoordinate2D c1 = [self.routeCoords[i - 1] MKCoordinateValue];
        CLLocationCoordinate2D c2 = [self.routeCoords[i] MKCoordinateValue];
        CLLocation *l1 = [[CLLocation alloc] initWithLatitude:c1.latitude longitude:c1.longitude];
        CLLocation *l2 = [[CLLocation alloc] initWithLatitude:c2.latitude longitude:c2.longitude];
        acc += [l1 distanceFromLocation:l2];
        [self.cumulativeDistances addObject:@(acc)];
    }
    self.totalDistance = acc;
}

- (void)rollNewLapVariationParametersIsFirstLap:(BOOL)isFirstLap {
    self.prevLapEndLateralMeters = isFirstLap ? 0.0 : self.lastAppliedLateralMeters;
    self.wavePhase1 = [self randomUniformBetween:0.0 and:M_PI * 2.0];
    self.wavePhase2 = [self randomUniformBetween:0.0 and:M_PI * 2.0];
    self.wavePhase3 = [self randomUniformBetween:0.0 and:M_PI * 2.0];
    self.speedWavePhase = [self randomUniformBetween:0.0 and:M_PI * 2.0];

    self.waveAmp1 = [self randomUniformBetween:0.28 and:0.52];
    self.waveAmp2 = [self randomUniformBetween:0.14 and:0.30];
    self.waveAmp3 = [self randomUniformBetween:0.06 and:0.16];
    self.lapLaneBias = [self randomUniformBetween:-0.48 and:0.48];
    self.lapPaceFactor = [self randomUniformBetween:0.965 and:1.035];
}

- (double)computeLateralOffsetAtLapDistance:(double)lapDist turnAngle:(double)turnAngle {
    if (!self.organicVariationEnabled || self.maxLateralDriftMeters <= 0.05 || self.totalDistance <= 1.0) {
        return 0.0;
    }

    double progress = fmax(0.0, fmin(1.0, lapDist / self.totalDistance));
    double theta = progress * M_PI * 2.0;

    double rawWave = self.lapLaneBias
                   + self.waveAmp1 * sin(theta + self.wavePhase1)
                   + self.waveAmp2 * sin(2.0 * theta + self.wavePhase2)
                   + self.waveAmp3 * sin(3.0 * theta + self.wavePhase3);

    if (turnAngle > 18.0) {
        double cornerWeight = fmin(0.28, (turnAngle - 18.0) / 140.0);
        rawWave -= cornerWeight;
    }

    double clampedWave = fmax(-1.0, fmin(1.0, rawWave));
    double targetLateral = clampedWave * self.maxLateralDriftMeters;

    if (self.currentLap > 1 && lapDist < 35.0) {
        double t = fmax(0.0, fmin(1.0, lapDist / 35.0));
        double smoothT = 0.5 - 0.5 * cos(t * M_PI);
        targetLateral = self.prevLapEndLateralMeters * (1.0 - smoothT) + targetLateral * smoothT;
    }

    return targetLateral;
}

- (CLLocationCoordinate2D)applyLateralOffsetMeters:(double)lateralMeters
                                    microEastMeters:(double)microEast
                                   microNorthMeters:(double)microNorth
                                         atDistance:(double)routeDist {
    CLLocationCoordinate2D base = [self coordinateAtDistance:routeDist];
    CLLocationCoordinate2D ahead = [self coordinateAtDistance:(routeDist + (self.movingForward ? 8.0 : -8.0))];

    double cosLat = cos(base.latitude * M_PI / 180.0);
    double dx = (ahead.longitude - base.longitude) * kMetersPerDegLat * cosLat;
    double dy = (ahead.latitude - base.latitude) * kMetersPerDegLat;
    double len = hypot(dx, dy);

    double offsetEast = microEast;
    double offsetNorth = microNorth;

    if (len > 1e-5) {
        double nx = -dy / len;
        double ny =  dx / len;
        offsetEast  += nx * lateralMeters;
        offsetNorth += ny * lateralMeters;
    }

    return CLLocationCoordinate2DMake(base.latitude + offsetNorth / kMetersPerDegLat,
                                      base.longitude + offsetEast / (kMetersPerDegLat * cosLat));
}

- (CLLocationCoordinate2D)prepareNextStartCoordinateForRoute:(NSArray<NSValue *> *)mapCoordinates {
    if (mapCoordinates.count < 2) {
        return kCLLocationCoordinate2DInvalid;
    }
    [self buildRouteMetricsFromCoordinates:mapCoordinates];

    if (self.closedLoopEnabled && self.randomizeStartPointEnabled && self.totalDistance > 25.0) {
        self.runStartOffsetMeters = [self randomUniformBetween:0.0 and:self.totalDistance];
    } else {
        self.runStartOffsetMeters = 0.0;
    }
    self.hasPreparedStartOffset = YES;
    self.currentLap = 1;
    [self rollNewLapVariationParametersIsFirstLap:YES];

    double initialLateral = [self computeLateralOffsetAtLapDistance:0.0 turnAngle:0.0];
    self.lastAppliedLateralMeters = initialLateral;
    return [self applyLateralOffsetMeters:initialLateral
                          microEastMeters:0.0
                         microNorthMeters:0.0
                               atDistance:self.runStartOffsetMeters];
}

#pragma mark - 生物力学步频与步幅模型

- (void)updateBiomechanicsForSpeed:(double)speedMPS dt:(double)dt {
    if (self.transportMode == RouteTransportModeCycle || self.transportMode == RouteTransportModeDrive || speedMPS < 0.25) {
        self.currentCadenceSPM = 0.0;
        self.currentStrideMeters = 0.0;
        return;
    }

    double walkStrideBase = 0.74;
    double runStrideBase = 1.02;
    double cadenceBias = 0.0;
    double minSPM = 90.0, maxSPM = 205.0;

    switch (self.runnerProfile) {
        case RunnerProfileYoungMale:
            walkStrideBase = 0.76; runStrideBase = 1.06; cadenceBias = 0.0;
            minSPM = 95.0; maxSPM = 198.0;
            break;
        case RunnerProfileYoungFemale:
            walkStrideBase = 0.67; runStrideBase = 0.92; cadenceBias = 6.0;
            minSPM = 100.0; maxSPM = 205.0;
            break;
        case RunnerProfileMiddleAge:
            walkStrideBase = 0.71; runStrideBase = 0.95; cadenceBias = -4.0;
            minSPM = 90.0; maxSPM = 186.0;
            break;
        case RunnerProfileSenior:
            walkStrideBase = 0.62; runStrideBase = 0.78; cadenceBias = -8.0;
            minSPM = 85.0; maxSPM = 165.0;
            break;
    }

    double stride = 0.72;
    if (self.transportMode == RouteTransportModeWalk || speedMPS < 2.0) {
        stride = walkStrideBase * (0.85 + 0.12 * speedMPS);
    } else {
        stride = runStrideBase * (0.72 + 0.11 * speedMPS);
    }

    double strideJitter = [self randomUniformBetween:0.975 and:1.025];
    stride = fmax(0.45, fmin(1.65, stride * strideJitter));

    double spm = (speedMPS / stride) * 60.0 + cadenceBias * 0.25 + [self randomUniformBetween:-2.0 and:2.0];
    spm = fmax(minSPM, fmin(maxSPM, spm));

    self.currentCadenceSPM = spm;
    self.currentStrideMeters = speedMPS / (spm / 60.0);

    self.fractionalSteps += (spm / 60.0) * dt;
    NSInteger whole = (NSInteger)floor(self.fractionalSteps);
    if (whole > 0) {
        self.totalSimulatedSteps += whole;
        self.fractionalSteps -= whole;
    }
}

#pragma mark - 交通模式物理参数

- (double)cruiseSpeedForMode:(RouteTransportMode)mode {
    switch (mode) {
        case RouteTransportModeWalk:  return 1.4;
        case RouteTransportModeRun:   return 2.9;
        case RouteTransportModeCycle: return 5.2;
        case RouteTransportModeDrive: return 13.5;
    }
}

- (double)maxAccelForMode:(RouteTransportMode)mode {
    switch (mode) {
        case RouteTransportModeWalk:  return 0.7;
        case RouteTransportModeRun:   return 1.2;
        case RouteTransportModeCycle: return 1.1;
        case RouteTransportModeDrive: return 2.2;
    }
}

- (double)maxDecelForMode:(RouteTransportMode)mode {
    switch (mode) {
        case RouteTransportModeWalk:  return 0.9;
        case RouteTransportModeRun:   return 1.5;
        case RouteTransportModeCycle: return 1.8;
        case RouteTransportModeDrive: return 3.2;
    }
}

- (double)lookAheadDistanceForMode:(RouteTransportMode)mode {
    switch (mode) {
        case RouteTransportModeWalk:  return 10.0;
        case RouteTransportModeRun:   return 16.0;
        case RouteTransportModeCycle: return 25.0;
        case RouteTransportModeDrive: return 45.0;
    }
}

#pragma mark - 断点快照保存与恢复

- (void)saveCheckpointNow {
    if (!self.isRunning || self.routeCoords.count < 2) return;
    NSMutableArray *packed = [NSMutableArray arrayWithCapacity:self.routeCoords.count];
    for (NSValue *v in self.routeCoords) {
        CLLocationCoordinate2D c = [v MKCoordinateValue];
        [packed addObject:@[@(c.latitude), @(c.longitude)]];
    }
    NSDictionary *snap = @{
        @"routeTitle": self.activeRouteTitle ?: @"未命名路线",
        @"coords": packed,
        @"currentLap": @(self.currentLap),
        @"targetLaps": @(self.targetLaps),
        @"lapTraveledDistance": @(self.lapTraveledDistance),
        @"cumulativeDistance": @(self.cumulativeDistance),
        @"elapsedSeconds": @(self.elapsedSeconds),
        @"totalSimulatedSteps": @(self.totalSimulatedSteps),
        @"runStartOffsetMeters": @(self.runStartOffsetMeters),
        @"closedLoopEnabled": @(self.closedLoopEnabled),
        @"movingForward": @(self.movingForward),
        @"transportMode": @(self.transportMode),
        @"runnerProfile": @(self.runnerProfile),
        @"customCruiseSpeedMPS": @(self.customCruiseSpeedMPS),
        @"organicVariationEnabled": @(self.organicVariationEnabled),
        @"maxLateralDriftMeters": @(self.maxLateralDriftMeters),
        @"savedAt": @([[NSDate date] timeIntervalSince1970])
    };
    [[SimStorageManager sharedManager] saveRunCheckpoint:snap];
    self.lastCheckpointSaveTime = CACurrentMediaTime();
}

- (BOOL)resumeFromCheckpoint:(NSDictionary *)checkpoint {
    NSArray *packed = checkpoint[@"coords"];
    if (![packed isKindOfClass:[NSArray class]] || packed.count < 2) return NO;
    NSMutableArray<NSValue *> *coords = [NSMutableArray arrayWithCapacity:packed.count];
    for (NSArray *pair in packed) {
        if ([pair isKindOfClass:[NSArray class]] && pair.count >= 2) {
            [coords addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake([pair[0] doubleValue], [pair[1] doubleValue])]];
        }
    }
    if (coords.count < 2) return NO;

    self.runGeneration += 1;
    self.activeRouteTitle = checkpoint[@"routeTitle"] ?: @"恢复的路线";
    self.closedLoopEnabled = [checkpoint[@"closedLoopEnabled"] boolValue];
    self.targetLaps = [checkpoint[@"targetLaps"] integerValue];
    self.transportMode = (RouteTransportMode)[checkpoint[@"transportMode"] integerValue];
    self.runnerProfile = (RunnerProfileType)[checkpoint[@"runnerProfile"] integerValue];
    self.customCruiseSpeedMPS = [checkpoint[@"customCruiseSpeedMPS"] doubleValue];
    self.organicVariationEnabled = [checkpoint[@"organicVariationEnabled"] boolValue];
    self.maxLateralDriftMeters = [checkpoint[@"maxLateralDriftMeters"] doubleValue];

    [self buildRouteMetricsFromCoordinates:coords];
    self.runStartOffsetMeters = [checkpoint[@"runStartOffsetMeters"] doubleValue];
    self.hasPreparedStartOffset = NO;
    self.currentLap = MAX(1, [checkpoint[@"currentLap"] integerValue]);
    self.lapTraveledDistance = fmax(0.0, fmin(self.totalDistance, [checkpoint[@"lapTraveledDistance"] doubleValue]));
    self.cumulativeDistance = fmax(0.0, [checkpoint[@"cumulativeDistance"] doubleValue]);
    self.elapsedSeconds = fmax(0.0, [checkpoint[@"elapsedSeconds"] doubleValue]);
    self.totalSimulatedSteps = MAX(0, [checkpoint[@"totalSimulatedSteps"] integerValue]);
    self.movingForward = (checkpoint[@"movingForward"] != nil) ? [checkpoint[@"movingForward"] boolValue] : YES;

    [self rollNewLapVariationParametersIsFirstLap:NO];
    self.runFormFactor = self.organicVariationEnabled ? [self randomUniformBetween:0.97 and:1.03] : 1.0;
    self.currentSpeed = fmax(1.0, self.customCruiseSpeedMPS * 0.7);
    self.fractionalSteps = 0.0;
    self.microJitterEast = 0.0;
    self.microJitterNorth = 0.0;
    self.currentAltitude = 18.0;
    self.currentAccuracy = 6.0;
    self.trafficStopCountdown = 0;
    self.distanceSinceLastStop = 0.0;
    self.hasLastEmittedCoord = NO;
    [self.actualTrailCoords removeAllObjects];
    self.phaseStatus = @"断点恢复巡航";
    self.isRunning = YES;
    self.isPaused = NO;
    self.lastTickMediaTime = CACurrentMediaTime();
    self.lastCheckpointSaveTime = self.lastTickMediaTime;

    [self startSilentAudioKeepAliveIfNeeded];
    [self emitCurrentPointWithTurnAngle:0.0];
    [self scheduleNextTickForGeneration:self.runGeneration];
    return YES;
}

#pragma mark - 生命周期控制

- (void)startRouteWithMapCoordinates:(NSArray<NSValue *> *)mapCoordinates {
    if (mapCoordinates.count < 2) return;
    self.runGeneration += 1;

    [self buildRouteMetricsFromCoordinates:mapCoordinates];

    if (!self.hasPreparedStartOffset) {
        if (self.closedLoopEnabled && self.randomizeStartPointEnabled && self.totalDistance > 25.0) {
            self.runStartOffsetMeters = [self randomUniformBetween:0.0 and:self.totalDistance];
        } else {
            self.runStartOffsetMeters = 0.0;
        }
        [self rollNewLapVariationParametersIsFirstLap:YES];
    }
    self.hasPreparedStartOffset = NO;

    self.runFormFactor = self.organicVariationEnabled ? [self randomUniformBetween:0.97 and:1.03] : 1.0;
    self.lapTraveledDistance = 0.0;
    self.cumulativeDistance = 0.0;
    self.elapsedSeconds = 0.0;
    self.movingForward = YES;
    self.currentLap = 1;
    self.currentSpeed = 0.0;
    self.currentCadenceSPM = 0.0;
    self.currentStrideMeters = 0.0;
    self.totalSimulatedSteps = 0;
    self.fractionalSteps = 0.0;
    self.microJitterEast = 0.0;
    self.microJitterNorth = 0.0;
    self.currentAltitude = 18.0 + [self randomUniformBetween:-2.0 and:4.0];
    self.currentAccuracy = [self randomUniformBetween:5.0 and:7.5];
    self.trafficStopCountdown = 0;
    self.distanceSinceLastStop = 0.0;
    self.hasLastEmittedCoord = NO;
    [self.actualTrailCoords removeAllObjects];
    self.phaseStatus = @"起步加速";
    self.isRunning = YES;
    self.isPaused = NO;
    self.lastTickMediaTime = CACurrentMediaTime();
    self.lastCheckpointSaveTime = self.lastTickMediaTime;

    [self startSilentAudioKeepAliveIfNeeded];
    [self emitCurrentPointWithTurnAngle:0.0];
    [self saveCheckpointNow];
    [self scheduleNextTickForGeneration:self.runGeneration];
}

- (void)pause {
    if (!self.isRunning) return;
    self.isPaused = YES;
    self.phaseStatus = @"已暂停";
    [self stopSilentAudioKeepAlive];
    [self saveCheckpointNow];
}

- (void)resume {
    if (!self.isRunning) return;
    self.isPaused = NO;
    self.lastTickMediaTime = CACurrentMediaTime();
    self.phaseStatus = @"恢复行进";
    [self startSilentAudioKeepAliveIfNeeded];
}

- (void)stopAndKeepLocation:(BOOL)keepLocation {
    self.runGeneration += 1;
    self.isRunning = NO;
    self.isPaused = NO;
    self.hasPreparedStartOffset = NO;
    self.currentSpeed = 0.0;
    self.currentCadenceSPM = 0.0;
    self.trafficStopCountdown = 0;
    self.phaseStatus = @"已停止";
    [self stopSilentAudioKeepAlive];
    [[SimStorageManager sharedManager] clearRunCheckpoint];
    if (!keepLocation) {
        [[LocationSimEngine sharedEngine] stopSimulationWithError:nil];
    }
}

- (void)scheduleNextTickForGeneration:(uint64_t)gen {
    if (!self.isRunning || gen != self.runGeneration) return;
    double delay = self.organicVariationEnabled ? [self randomUniformBetween:0.92 and:1.08] : 1.0;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || !weakSelf.isRunning || gen != weakSelf.runGeneration) return;
        [weakSelf handleTickForGeneration:gen];
    });
}

#pragma mark - 物理动力学与后台无损子步补偿

- (double)activeRouteDistancePosition {
    if (self.totalDistance <= 0.1) return 0.0;
    if (self.closedLoopEnabled) {
        return fmod(self.runStartOffsetMeters + self.lapTraveledDistance + self.totalDistance, self.totalDistance);
    }
    return fmax(0.0, fmin(self.totalDistance, self.lapTraveledDistance));
}

/// 返回 YES 表示已完成全部圈数并停止
- (BOOL)advancePhysicsBySubDt:(double)dt outTurnAngle:(double *)outTurnAngle {
    self.elapsedSeconds += dt;

    double baseCruise = (self.customCruiseSpeedMPS > 0.1) ? self.customCruiseSpeedMPS : [self cruiseSpeedForMode:self.transportMode];
    double maxAccel = [self maxAccelForMode:self.transportMode] * dt;
    double maxDecel = [self maxDecelForMode:self.transportMode] * dt;

    BOOL canTrafficStop = self.trafficStopEnabled &&
        (self.transportMode == RouteTransportModeCycle || self.transportMode == RouteTransportModeDrive);

    if (self.trafficStopCountdown > 0) {
        self.trafficStopCountdown = MAX(0, self.trafficStopCountdown - (NSInteger)llround(dt));
    } else if (canTrafficStop && self.distanceSinceLastStop > 180.0 && self.currentSpeed > 1.0) {
        if (arc4random_uniform(1000) < 25) {
            self.trafficStopCountdown = 8 + (NSInteger)arc4random_uniform(11);
            self.distanceSinceLastStop = 0.0;
        }
    }

    double paceMod = 1.0;
    if (self.organicVariationEnabled) {
        double lapProgress = fmax(0.0, fmin(1.0, self.lapTraveledDistance / self.totalDistance));
        double warmUpAndFatigue = 1.0;
        if (self.targetLaps >= 3) {
            if (self.currentLap == 1 && lapProgress < 0.6) {
                warmUpAndFatigue = 0.94 + 0.06 * (lapProgress / 0.6);
            } else {
                double overallProgress = (double)(self.currentLap - 1) / (double)MAX(1, self.targetLaps - 1);
                warmUpAndFatigue = 1.0 - 0.055 * overallProgress;
                if (self.currentLap == self.targetLaps && (self.totalDistance - self.lapTraveledDistance) < 150.0 && (self.totalDistance - self.lapTraveledDistance) > 20.0) {
                    warmUpAndFatigue *= 1.045;
                }
            }
        }
        double breathWave = 1.0 + 0.032 * sin(lapProgress * M_PI * 4.0 + self.speedWavePhase);
        paceMod = self.runFormFactor * self.lapPaceFactor * warmUpAndFatigue * breathWave * [self randomUniformBetween:0.97 and:1.03];
    } else {
        paceMod = [self randomUniformBetween:0.95 and:1.05];
    }

    double targetSpeed = baseCruise * paceMod;
    double turnAngle = [self upcomingTurnAngleDegrees];
    if (outTurnAngle) *outTurnAngle = turnAngle;
    BOOL isCornering = NO;

    if (self.trafficStopCountdown > 0) {
        targetSpeed = 0.0;
    } else if (turnAngle > 28.0) {
        isCornering = YES;
        double factor = fmax(0.45, 1.0 - (turnAngle - 22.0) / 120.0);
        targetSpeed = baseCruise * paceMod * factor;
    }

    BOOL isLastLap = (self.targetLaps > 0 && self.currentLap >= self.targetLaps);
    if (isLastLap) {
        double distToEnd = self.closedLoopEnabled
            ? (self.totalDistance - self.lapTraveledDistance)
            : (self.movingForward ? (self.totalDistance - self.lapTraveledDistance) : self.lapTraveledDistance);
        if (distToEnd < baseCruise * 2.5) {
            targetSpeed = fmin(targetSpeed, fmax(0.75, distToEnd * 0.45));
        }
    }

    if (self.currentSpeed < targetSpeed) {
        self.currentSpeed = fmin(targetSpeed, self.currentSpeed + maxAccel);
    } else if (self.currentSpeed > targetSpeed) {
        self.currentSpeed = fmax(targetSpeed, self.currentSpeed - maxDecel);
    }

    if (self.trafficStopCountdown > 0) {
        self.phaseStatus = (self.currentSpeed > 0.3) ? @"路口减速停车" : [NSString stringWithFormat:@"路口停等 (%lds)", (long)self.trafficStopCountdown];
    } else if (isCornering) {
        self.phaseStatus = @"弯道切线降速";
    } else if (self.currentSpeed < baseCruise * 0.75) {
        self.phaseStatus = @"起步加速中";
    } else if (self.organicVariationEnabled && fabs(self.lastAppliedLateralMeters) > 0.6) {
        self.phaseStatus = (self.lastAppliedLateralMeters > 0) ? @"内道平滑巡航" : @"外道平滑巡航";
    } else {
        self.phaseStatus = @"自然巡航";
    }

    [self updateBiomechanicsForSpeed:self.currentSpeed dt:dt];

    double step = self.currentSpeed * dt;
    self.distanceSinceLastStop += step;
    self.cumulativeDistance += step;

    if (self.closedLoopEnabled) {
        self.lapTraveledDistance += step;
        if (self.lapTraveledDistance >= self.totalDistance) {
            if (self.targetLaps > 0 && self.currentLap >= self.targetLaps) {
                self.lapTraveledDistance = self.totalDistance;
                self.currentSpeed = 0.0;
                self.currentCadenceSPM = 0.0;
                return YES;
            } else {
                self.lapTraveledDistance = fmod(self.lapTraveledDistance, self.totalDistance);
                self.currentLap += 1;
                [self rollNewLapVariationParametersIsFirstLap:NO];
            }
        }
    } else {
        if (self.movingForward) {
            self.lapTraveledDistance += step;
            if (self.lapTraveledDistance >= self.totalDistance) {
                if (self.targetLaps > 0 && self.currentLap >= self.targetLaps) {
                    self.lapTraveledDistance = self.totalDistance;
                    self.currentSpeed = 0.0;
                    self.currentCadenceSPM = 0.0;
                    return YES;
                }
                self.lapTraveledDistance = self.totalDistance;
                self.movingForward = NO;
                self.currentLap += 1;
                self.currentSpeed *= 0.3;
                [self rollNewLapVariationParametersIsFirstLap:NO];
            }
        } else {
            self.lapTraveledDistance -= step;
            if (self.lapTraveledDistance <= 0.0) {
                if (self.targetLaps > 0 && self.currentLap >= self.targetLaps) {
                    self.lapTraveledDistance = 0.0;
                    self.currentSpeed = 0.0;
                    self.currentCadenceSPM = 0.0;
                    return YES;
                }
                self.lapTraveledDistance = 0.0;
                self.movingForward = YES;
                self.currentLap += 1;
                self.currentSpeed *= 0.3;
                [self rollNewLapVariationParametersIsFirstLap:NO];
            }
        }
    }
    return NO;
}

- (void)handleTickForGeneration:(uint64_t)gen {
    CFTimeInterval now = CACurrentMediaTime();
    double rawDt = now - self.lastTickMediaTime;
    self.lastTickMediaTime = now;
    // 允许最多 120s 的后台唤醒时间补偿，绝不截断吞里程
    double totalDt = fmax(0.25, fmin(120.0, rawDt));

    if (!self.isRunning || self.totalDistance <= 0.1) return;
    if (self.isPaused) {
        [self scheduleNextTickForGeneration:gen];
        return;
    }

    double remaining = totalDt;
    double lastTurnAngle = 0.0;
    BOOL finished = NO;

    while (remaining > 0.001) {
        double subDt = (remaining > 1.35) ? 1.0 : remaining;
        remaining -= subDt;
        finished = [self advancePhysicsBySubDt:subDt outTurnAngle:&lastTurnAngle];
        if (finished) break;
        // 后台补偿中间点仅记录轨迹，避免刷爆 UI 回调
        if (remaining > 0.001) {
            double routePos = [self activeRouteDistancePosition];
            double latM = [self computeLateralOffsetAtLapDistance:self.lapTraveledDistance turnAngle:lastTurnAngle];
            self.lastAppliedLateralMeters = latM;
            CLLocationCoordinate2D midCoord = [self applyLateralOffsetMeters:latM microEastMeters:0 microNorthMeters:0 atDistance:routePos];
            [self appendTrailCoordinate:midCoord];
        }
    }

    if (finished) {
        [self emitCurrentPointWithTurnAngle:0.0];
        NSInteger done = self.currentLap;
        CLLocationDistance totalCum = self.cumulativeDistance;
        NSTimeInterval totalTime = self.elapsedSeconds;
        [self stopAndKeepLocation:YES];
        if ([self.delegate respondsToSelector:@selector(routeSimDidFinishWithCompletedLaps:cumulativeDistance:elapsedSeconds:)]) {
            [self.delegate routeSimDidFinishWithCompletedLaps:done
                                           cumulativeDistance:totalCum
                                               elapsedSeconds:totalTime];
        }
        return;
    }

    [self emitCurrentPointWithTurnAngle:lastTurnAngle];

    // 每 10 秒保存一次断点快照
    if ((now - self.lastCheckpointSaveTime) >= 10.0) {
        [self saveCheckpointNow];
    }

    [self scheduleNextTickForGeneration:gen];
}

- (void)appendTrailCoordinate:(CLLocationCoordinate2D)coord {
    [self.actualTrailCoords addObject:[NSValue valueWithMKCoordinate:coord]];
    // 稀疏压缩旧半段轨迹，而不是截断删除头部，50 圈跑满也能看到完整变道全貌
    if (self.actualTrailCoords.count >= kMaxTrailPoints) {
        NSUInteger compressEnd = 1600;
        NSMutableArray<NSValue *> *compressed = [NSMutableArray arrayWithCapacity:(kMaxTrailPoints - 600)];
        for (NSUInteger i = 0; i < compressEnd; i += 2) {
            [compressed addObject:self.actualTrailCoords[i]];
        }
        for (NSUInteger i = compressEnd; i < self.actualTrailCoords.count; i++) {
            [compressed addObject:self.actualTrailCoords[i]];
        }
        self.actualTrailCoords = compressed;
    }
}

- (double)upcomingTurnAngleDegrees {
    if (self.routeCoords.count < 3) return 0.0;
    double lookAhead = [self lookAheadDistanceForMode:self.transportMode];
    double dNow = [self activeRouteDistancePosition];
    double dAhead = dNow + (self.movingForward ? lookAhead : -lookAhead);
    if (self.closedLoopEnabled && self.totalDistance > 0.1) {
        dAhead = fmod(dAhead + self.totalDistance, self.totalDistance);
    } else {
        dAhead = fmax(0.0, fmin(self.totalDistance, dAhead));
    }
    CLLocationDirection b1 = [self bearingAtDistance:dNow];
    CLLocationDirection b2 = [self bearingAtDistance:dAhead];
    double diff = fabs(b2 - b1);
    if (diff > 180.0) diff = 360.0 - diff;
    return diff;
}

- (CLLocationDirection)bearingAtDistance:(double)dist {
    NSUInteger segIndex = [self segmentIndexForDistance:dist];
    CLLocationCoordinate2D c1 = [self.routeCoords[segIndex] MKCoordinateValue];
    CLLocationCoordinate2D c2 = [self.routeCoords[segIndex + 1] MKCoordinateValue];
    return self.movingForward ? [self bearingFrom:c1 to:c2] : [self bearingFrom:c2 to:c1];
}

- (NSUInteger)segmentIndexForDistance:(double)dist {
    NSUInteger segIndex = 0;
    for (NSUInteger i = 1; i < self.cumulativeDistances.count; i++) {
        if (dist <= [self.cumulativeDistances[i] doubleValue]) {
            segIndex = i - 1;
            break;
        }
        segIndex = i - 1;
    }
    return segIndex;
}

- (CLLocationCoordinate2D)coordinateAtDistance:(double)dist {
    if (self.totalDistance > 0.1) {
        if (self.closedLoopEnabled) {
            dist = fmod(dist + self.totalDistance, self.totalDistance);
        } else {
            dist = fmax(0.0, fmin(self.totalDistance, dist));
        }
    }
    NSUInteger seg = [self segmentIndexForDistance:dist];
    double d0 = [self.cumulativeDistances[seg] doubleValue];
    double d1 = [self.cumulativeDistances[seg + 1] doubleValue];
    double r = (d1 > d0) ? ((dist - d0) / (d1 - d0)) : 0.0;
    r = fmax(0.0, fmin(1.0, r));
    CLLocationCoordinate2D p1 = [self.routeCoords[seg] MKCoordinateValue];
    CLLocationCoordinate2D p2 = [self.routeCoords[seg + 1] MKCoordinateValue];
    return CLLocationCoordinate2DMake(p1.latitude + (p2.latitude - p1.latitude) * r,
                                      p1.longitude + (p2.longitude - p1.longitude) * r);
}

- (void)emitCurrentPointWithTurnAngle:(double)turnAngle {
    if (self.routeCoords.count < 2) return;

    double routePos = [self activeRouteDistancePosition];
    double lateralMeters = [self computeLateralOffsetAtLapDistance:self.lapTraveledDistance turnAngle:turnAngle];
    self.lastAppliedLateralMeters = lateralMeters;

    double microSigma = (self.currentSpeed < 0.2) ? 0.08 : 0.18;
    double maxMicro = 0.42;
    self.microJitterEast  = fmax(-maxMicro, fmin(maxMicro, 0.80 * self.microJitterEast  + [self randomUniformBetween:-microSigma and:microSigma]));
    self.microJitterNorth = fmax(-maxMicro, fmin(maxMicro, 0.80 * self.microJitterNorth + [self randomUniformBetween:-microSigma and:microSigma]));

    self.currentAltitude = fmax(5.0, fmin(80.0, self.currentAltitude + [self randomUniformBetween:-0.18 and:0.18]));
    self.currentAccuracy = fmax(4.2, fmin(10.8, 0.86 * self.currentAccuracy + 0.14 * [self randomUniformBetween:4.2 and:10.8]));

    CLLocationCoordinate2D mapCoord = [self applyLateralOffsetMeters:lateralMeters
                                                     microEastMeters:self.microJitterEast
                                                    microNorthMeters:self.microJitterNorth
                                                          atDistance:routePos];

    CLLocationCoordinate2D rawBase = [self coordinateAtDistance:routePos];
    CLLocationCoordinate2D aheadPt = [self coordinateAtDistance:(routePos + (self.movingForward ? 10.0 : -10.0))];
    CLLocationDirection course = [self bearingFrom:rawBase to:aheadPt];
    if (self.hasLastEmittedCoord && self.currentSpeed > 0.4) {
        CLLocation *lPrev = [[CLLocation alloc] initWithLatitude:self.lastEmittedMapCoord.latitude longitude:self.lastEmittedMapCoord.longitude];
        CLLocation *lCurr = [[CLLocation alloc] initWithLatitude:mapCoord.latitude longitude:mapCoord.longitude];
        if ([lPrev distanceFromLocation:lCurr] > 0.6) {
            course = [self bearingFrom:self.lastEmittedMapCoord to:mapCoord];
        }
    }
    self.lastEmittedMapCoord = mapCoord;
    self.hasLastEmittedCoord = YES;

    [self appendTrailCoordinate:mapCoord];

    CLLocationCoordinate2D wgs = self.convertGCJ02ToWGS84 ? [CoordTransform gcj02ToWgs84:mapCoord] : mapCoord;

    [[LocationSimEngine sharedEngine] startSimulationWithWGS84Coordinate:wgs
                                                                altitude:self.currentAltitude
                                                      horizontalAccuracy:self.currentAccuracy
                                                                  course:(self.currentSpeed > 0.2 ? course : -1.0)
                                                                   speed:self.currentSpeed
                                                                   error:nil];

    if ([self.delegate respondsToSelector:@selector(routeSimDidUpdateMapCoordinate:course:currentSpeed:phaseStatus:currentLap:targetLaps:traveledDistance:totalDistance:cumulativeDistance:elapsedSeconds:lateralDriftMeters:cadenceSPM:strideLength:totalSteps:actualTrail:)]) {
        [self.delegate routeSimDidUpdateMapCoordinate:mapCoord
                                               course:course
                                         currentSpeed:self.currentSpeed
                                          phaseStatus:self.phaseStatus
                                           currentLap:self.currentLap
                                           targetLaps:self.targetLaps
                                     traveledDistance:self.lapTraveledDistance
                                        totalDistance:self.totalDistance
                                   cumulativeDistance:self.cumulativeDistance
                                       elapsedSeconds:self.elapsedSeconds
                                   lateralDriftMeters:lateralMeters
                                           cadenceSPM:self.currentCadenceSPM
                                         strideLength:self.currentStrideMeters
                                           totalSteps:self.totalSimulatedSteps
                                          actualTrail:[self.actualTrailCoords copy]];
    }
}

- (CLLocationDirection)bearingFrom:(CLLocationCoordinate2D)from to:(CLLocationCoordinate2D)to {
    double lat1 = from.latitude * M_PI / 180.0;
    double lon1 = from.longitude * M_PI / 180.0;
    double lat2 = to.latitude * M_PI / 180.0;
    double lon2 = to.longitude * M_PI / 180.0;
    double dLon = lon2 - lon1;
    double y = sin(dLon) * cos(lat2);
    double x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon);
    double brng = atan2(y, x) * 180.0 / M_PI;
    return fmod(brng + 360.0, 360.0);
}

@end
