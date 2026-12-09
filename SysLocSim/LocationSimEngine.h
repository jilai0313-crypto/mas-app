#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LocationJitterMode) {
    LocationJitterModeStationary = 0,    // 绝对静止（仅刷新时间戳）
    LocationJitterModeMicroDrift = 1,    // 真实 GPS ±0.5m 微漂（默认，防腾讯系去重）
    LocationJitterModeWalkingWander = 2  // 半径 3~8m 自然徘徊漫步
};

@interface LocationSimEngine : NSObject

@property (nonatomic, assign, readonly) BOOL isSimulating;
@property (nonatomic, assign, readonly) CLLocationCoordinate2D activeWGS84Coordinate;
@property (nonatomic, assign, readonly) CLLocationDistance activeAltitude;
@property (nonatomic, assign, readonly) CLLocationAccuracy activeAccuracy;
@property (nonatomic, assign, readonly) LocationJitterMode activeJitterMode;
@property (nonatomic, copy, readonly, nullable) NSString *activeLocationName;
@property (nonatomic, strong, readonly, nullable) NSDate *lastInjectionDate;
@property (nonatomic, strong, readonly, nullable) NSDate *lastTeleportDate;
@property (nonatomic, assign, readonly) CLLocationCoordinate2D lastTeleportCoordinate;

+ (instancetype)sharedEngine;
+ (BOOL)isCLSimulationAvailable;
+ (CLLocationDistance)distanceFromCoordinate:(CLLocationCoordinate2D)a
                                toCoordinate:(CLLocationCoordinate2D)b;

/// 启动或切换单点定位（支持自定义海拔、精度、抖动模式与地点名称）
- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                jitterMode:(LocationJitterMode)jitterMode
                              locationName:(nullable NSString *)locationName
                                     error:(NSError * _Nullable * _Nullable)error;

/// 兼容旧版简写接口
- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error;

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error;

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error;

/// 虚拟摇杆 / 方向微调实时步进（不重启会话，丝滑推进坐标与航向）
- (BOOL)nudgeByEastMeters:(double)eastMeters
              northMeters:(double)northMeters
                    speed:(CLLocationSpeed)speed
                   course:(CLLocationDirection)course
                    error:(NSError * _Nullable * _Nullable)error;

/// 冷启动恢复上次单点接管状态（防止杀后台重开后 UI 误报真实定位）
- (void)restorePersistedStateIfNeeded;

- (BOOL)stopSimulationWithError:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
