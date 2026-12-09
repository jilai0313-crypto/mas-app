#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface SimStorageManager : NSObject

+ (instancetype)sharedManager;

// 收藏地点（支持单条删除与重命名）
- (NSArray<NSDictionary *> *)loadFavorites;
- (void)addFavoriteWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coord;
- (void)deleteFavoriteAtIndex:(NSUInteger)index;
- (void)renameFavoriteAtIndex:(NSUInteger)index toName:(NSString *)newName;
- (void)clearFavorites;

// 已保存轨迹库（独立 JSON 文件存储，支持单条删除、重命名与里程记录）
- (NSArray<NSDictionary *> *)loadSavedRoutes;
- (void)saveRouteWithName:(NSString *)name coords:(NSArray<NSValue *> *)coords;
- (void)deleteSavedRouteAtIndex:(NSUInteger)index;
- (void)renameSavedRouteAtIndex:(NSUInteger)index toName:(NSString *)newName;
- (void)clearSavedRoutes;

// 长跑断点快照（防杀后台丢进度）
- (void)saveRunCheckpoint:(NSDictionary *)snapshot;
- (nullable NSDictionary *)loadRunCheckpoint;
- (void)clearRunCheckpoint;

// 用户偏好持久化
@property (nonatomic, assign) BOOL crosshairVisible;
@property (nonatomic, assign) NSInteger crosshairStyle;
@property (nonatomic, assign) NSInteger mapStyle;
@property (nonatomic, assign) BOOL gcjConvertEnabled;
@property (nonatomic, assign) BOOL closedLoopEnabled;
@property (nonatomic, assign) BOOL trafficStopEnabled;
@property (nonatomic, assign) NSInteger configuredLaps;
@property (nonatomic, assign) NSInteger transportMode;
@property (nonatomic, assign) NSInteger runnerProfile;
@property (nonatomic, assign) double preferredSpeedKmh;

// v3.0 拟真多圈变异偏好
@property (nonatomic, assign) BOOL organicVariationEnabled;
@property (nonatomic, assign) BOOL randomizeStartPointEnabled;
@property (nonatomic, assign) double maxLateralDriftMeters;

// v3.3 后台保活与视角跟随偏好
@property (nonatomic, assign) BOOL backgroundKeepAliveEnabled;
@property (nonatomic, assign) BOOL followRunnerEnabled;

// v3.4 单点高级参数、虚拟摇杆与暗黑底图联动
@property (nonatomic, assign) double singlePointAltitude;
@property (nonatomic, assign) double singlePointAccuracy;
@property (nonatomic, assign) NSInteger singlePointJitterMode;
@property (nonatomic, assign) NSInteger joystickSpeedMode;
@property (nonatomic, assign) double joystickStepMeters;
@property (nonatomic, assign) BOOL autoDarkMapEnabled;

- (NSArray<NSString *> *)loadRecentSearches;
- (void)addRecentSearch:(NSString *)query;

@end

NS_ASSUME_NONNULL_END
