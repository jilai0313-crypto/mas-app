#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RouteTransportMode) {
    RouteTransportModeWalk = 0,
    RouteTransportModeRun = 1,
    RouteTransportModeCycle = 2,
    RouteTransportModeDrive = 3
};

typedef NS_ENUM(NSInteger, RunnerProfileType) {
    RunnerProfileYoungMale = 0,   // 青年男性（步幅偏大、步频稳健）
    RunnerProfileYoungFemale = 1, // 青年女性（步幅稍小、步频略高）
    RunnerProfileMiddleAge = 2,   // 中年跑者（步幅与步频适中）
    RunnerProfileSenior = 3       // 长者健走（小步幅、平缓步频）
};

@protocol RouteSimEngineDelegate <NSObject>
@optional
- (void)routeSimDidUpdateMapCoordinate:(CLLocationCoordinate2D)mapCoord
                                course:(CLLocationDirection)course
                          currentSpeed:(double)speedMPS
                           phaseStatus:(NSString *)phaseStatus
                            currentLap:(NSInteger)currentLap
                            targetLaps:(NSInteger)targetLaps
                      traveledDistance:(CLLocationDistance)traveled
                         totalDistance:(CLLocationDistance)total
                    cumulativeDistance:(CLLocationDistance)cumulativeDistance
                        elapsedSeconds:(NSTimeInterval)elapsedSeconds
                    lateralDriftMeters:(double)lateralDriftMeters
                            cadenceSPM:(double)cadenceSPM
                          strideLength:(double)strideLengthMeters
                            totalSteps:(NSInteger)totalSteps
                           actualTrail:(NSArray<NSValue *> *)actualTrail;
- (void)routeSimDidFinishWithCompletedLaps:(NSInteger)completedLaps
                        cumulativeDistance:(CLLocationDistance)cumulativeDistance
                            elapsedSeconds:(NSTimeInterval)elapsedSeconds;
@end

@interface RouteSimEngine : NSObject

@property (nonatomic, weak, nullable) id<RouteSimEngineDelegate> delegate;
@property (nonatomic, assign, readonly) BOOL isRunning;
@property (nonatomic, assign, readonly) BOOL isPaused;
@property (nonatomic, assign, readonly) NSInteger currentLap;
@property (nonatomic, assign, readonly) double currentCadenceSPM;
@property (nonatomic, assign, readonly) double currentStrideMeters;
@property (nonatomic, assign, readonly) NSInteger totalSimulatedSteps;
@property (nonatomic, assign, readonly) CLLocationDistance cumulativeDistance;
@property (nonatomic, assign, readonly) NSTimeInterval elapsedSeconds;

@property (nonatomic, assign) RouteTransportMode transportMode;
@property (nonatomic, assign) RunnerProfileType runnerProfile;
@property (nonatomic, assign) double customCruiseSpeedMPS;
@property (nonatomic, assign) BOOL closedLoopEnabled;
@property (nonatomic, assign) NSInteger targetLaps;
@property (nonatomic, assign) BOOL trafficStopEnabled;
@property (nonatomic, assign) BOOL convertGCJ02ToWGS84;

// v3.0 拟真多圈变异引擎参数
@property (nonatomic, assign) BOOL organicVariationEnabled;     // 每圈平滑变道 + 配速起伏 + 疲劳衰减
@property (nonatomic, assign) BOOL randomizeStartPointEnabled;  // 每次开跑随机起点（闭环模式）
@property (nonatomic, assign) double maxLateralDriftMeters;     // 最大横向变道幅度（米，推荐 1.5 ~ 3.5m）

// v3.3 后台防休眠与断点续跑
@property (nonatomic, assign) BOOL backgroundKeepAliveEnabled;  // 可选静音保活（不打断音乐与运动语音）
@property (nonatomic, copy, nullable) NSString *activeRouteTitle;

+ (instancetype)sharedEngine;
+ (NSString *)displayNameForProfile:(RunnerProfileType)profile;
+ (NSArray<NSValue *> *)generateStandard400mTrackAroundCenter:(CLLocationCoordinate2D)center
                                               bearingDegrees:(double)bearingDeg;

/// 预生成下一次开跑的随机起点（供“预定位到起点”无缝衔接，避免起步瞬移）
- (CLLocationCoordinate2D)prepareNextStartCoordinateForRoute:(NSArray<NSValue *> *)mapCoordinates;

- (void)startRouteWithMapCoordinates:(NSArray<NSValue *> *)mapCoordinates;
- (BOOL)resumeFromCheckpoint:(NSDictionary *)checkpoint;
- (void)saveCheckpointNow;
- (void)pause;
- (void)resume;
- (void)stopAndKeepLocation:(BOOL)keepLocation;

@end

NS_ASSUME_NONNULL_END
