#import "SimStorageManager.h"

static NSString *const kFavoritesStorageKey      = @"SysLocSim_Favorites_v1";
static NSString *const kLegacyRoutesStorageKey   = @"SysLocSim_SavedRoutes_v1";
static NSString *const kCrosshairVisibleKey      = @"SysLocSim_CrosshairVisible_v1";
static NSString *const kCrosshairStyleKey        = @"SysLocSim_CrosshairStyle_v1";
static NSString *const kMapStyleKey              = @"SysLocSim_MapStyle_v3";
static NSString *const kGCJConvertKey            = @"SysLocSim_GCJConvert_v3";
static NSString *const kClosedLoopKey            = @"SysLocSim_ClosedLoop_v3";
static NSString *const kTrafficStopKey           = @"SysLocSim_TrafficStop_v3";
static NSString *const kConfiguredLapsKey        = @"SysLocSim_ConfiguredLaps_v3";
static NSString *const kTransportModeKey         = @"SysLocSim_TransportMode_v3";
static NSString *const kRunnerProfileKey         = @"SysLocSim_RunnerProfile_v3";
static NSString *const kPreferredSpeedKmhKey     = @"SysLocSim_PreferredSpeedKmh_v3";
static NSString *const kOrganicVariationKey      = @"SysLocSim_OrganicVariation_v3";
static NSString *const kRandomizeStartKey        = @"SysLocSim_RandomizeStart_v3";
static NSString *const kMaxLateralDriftKey       = @"SysLocSim_MaxLateralDrift_v3";
static NSString *const kBgKeepAliveKey           = @"SysLocSim_BgKeepAlive_v33";
static NSString *const kFollowRunnerKey          = @"SysLocSim_FollowRunner_v33";
static NSString *const kSingleAltKey             = @"SysLocSim_SingleAlt_v34";
static NSString *const kSingleAccKey             = @"SysLocSim_SingleAcc_v34";
static NSString *const kSingleJitterKey          = @"SysLocSim_SingleJitter_v34";
static NSString *const kJoystickSpeedKey         = @"SysLocSim_JoystickSpeed_v34";
static NSString *const kJoystickStepKey          = @"SysLocSim_JoystickStep_v34";
static NSString *const kAutoDarkMapKey           = @"SysLocSim_AutoDarkMap_v34";
static NSString *const kRecentSearchKey          = @"SysLocSim_RecentSearch_v34";

@interface SimStorageManager ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *cachedRoutes;
@property (nonatomic, assign) BOOL routesLoaded;
@end

@implementation SimStorageManager

+ (instancetype)sharedManager {
    static SimStorageManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SimStorageManager alloc] init];
    });
    return instance;
}

- (NSUserDefaults *)ud {
    return [NSUserDefaults standardUserDefaults];
}

- (NSString *)storageDirectory {
    NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
    if (!base.length) {
        base = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: @"/tmp";
    }
    NSString *dir = [base stringByAppendingPathComponent:@"SysLocSim"];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return dir;
}

- (NSString *)routesFilePath {
    return [[self storageDirectory] stringByAppendingPathComponent:@"SysLocSim_Routes.json"];
}

- (NSString *)checkpointFilePath {
    return [[self storageDirectory] stringByAppendingPathComponent:@"SysLocSim_Checkpoint.json"];
}

#pragma mark - 收藏地点

- (NSArray<NSDictionary *> *)loadFavorites {
    NSArray *list = [[self ud] arrayForKey:kFavoritesStorageKey];
    return list ?: @[];
}

- (void)addFavoriteWithName:(NSString *)name coordinate:(CLLocationCoordinate2D)coord {
    NSString *clean = (name.length > 0) ? name : @"未命名地点";
    NSMutableArray *list = [[self loadFavorites] mutableCopy];
    [list insertObject:@{
        @"name": clean,
        @"lat": @(coord.latitude),
        @"lon": @(coord.longitude)
    } atIndex:0];
    [[self ud] setObject:list forKey:kFavoritesStorageKey];
    [[self ud] synchronize];
}

- (void)deleteFavoriteAtIndex:(NSUInteger)index {
    NSMutableArray *list = [[self loadFavorites] mutableCopy];
    if (index >= list.count) return;
    [list removeObjectAtIndex:index];
    [[self ud] setObject:list forKey:kFavoritesStorageKey];
    [[self ud] synchronize];
}

- (void)renameFavoriteAtIndex:(NSUInteger)index toName:(NSString *)newName {
    NSString *clean = [newName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0) return;
    NSMutableArray *list = [[self loadFavorites] mutableCopy];
    if (index >= list.count) return;
    NSMutableDictionary *item = [list[index] mutableCopy];
    item[@"name"] = clean;
    list[index] = [item copy];
    [[self ud] setObject:list forKey:kFavoritesStorageKey];
    [[self ud] synchronize];
}

- (void)clearFavorites {
    [[self ud] removeObjectForKey:kFavoritesStorageKey];
    [[self ud] synchronize];
}

#pragma mark - 已保存轨迹库（独立 JSON 文件 + 旧版自动迁移）

- (double)computeDistanceForCoords:(NSArray<NSValue *> *)coords {
    if (coords.count < 2) return 0.0;
    double total = 0.0;
    CLLocation *prev = nil;
    for (NSValue *v in coords) {
        CLLocationCoordinate2D c = [v MKCoordinateValue];
        CLLocation *cur = [[CLLocation alloc] initWithLatitude:c.latitude longitude:c.longitude];
        if (prev) total += [cur distanceFromLocation:prev];
        prev = cur;
    }
    return total;
}

- (void)ensureRoutesLoaded {
    if (self.routesLoaded) return;
    self.routesLoaded = YES;
    self.cachedRoutes = [NSMutableArray array];

    // 1. 优先读 Application Support/SysLocSim/SysLocSim_Routes.json
    NSData *data = [NSData dataWithContentsOfFile:[self routesFilePath]];
    if (data.length > 0) {
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if ([obj isKindOfClass:[NSArray class]] && [(NSArray *)obj count] > 0) {
            [self.cachedRoutes addObjectsFromArray:(NSArray *)obj];
            return;
        }
    }

    // 2. 兼容旧版 Documents/SysLocSim_Routes.json
    NSString *oldDoc = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    if (oldDoc.length > 0) {
        NSData *oldData = [NSData dataWithContentsOfFile:[oldDoc stringByAppendingPathComponent:@"SysLocSim_Routes.json"]];
        if (oldData.length > 0) {
            id obj = [NSJSONSerialization JSONObjectWithData:oldData options:0 error:nil];
            if ([obj isKindOfClass:[NSArray class]] && [(NSArray *)obj count] > 0) {
                [self.cachedRoutes addObjectsFromArray:(NSArray *)obj];
                [self persistRoutesToDisk];
                return;
            }
        }
    }

    // 3. NSUserDefaults 兜底读取（确保 Rootless 系统 App 绝不丢存档）
    NSArray *backup = [[self ud] arrayForKey:kLegacyRoutesStorageKey];
    if (backup.count > 0) {
        [self.cachedRoutes addObjectsFromArray:backup];
        [self persistRoutesToDisk];
    }
}

- (void)persistRoutesToDisk {
    NSArray *snapshot = [self.cachedRoutes copy];
    NSString *path = [self routesFilePath];
    NSData *json = [NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
    BOOL fileOK = NO;
    if (json) {
        fileOK = [json writeToFile:path atomically:NO];
    }
    // 双写备份到 NSUserDefaults（最多保留最近 10 条轻量化备份，确保重进 App 100% 不丢）
    NSArray *udBackup = (snapshot.count > 10) ? [snapshot subarrayWithRange:NSMakeRange(0, 10)] : snapshot;
    [[self ud] setObject:udBackup forKey:kLegacyRoutesStorageKey];
    [[self ud] synchronize];
    (void)fileOK;
}

- (NSArray<NSDictionary *> *)loadSavedRoutes {
    [self ensureRoutesLoaded];
    return [self.cachedRoutes copy];
}

- (void)saveRouteWithName:(NSString *)name coords:(NSArray<NSValue *> *)coords {
    if (coords.count < 2) return;
    [self ensureRoutesLoaded];

    NSString *cleanName = (name.length > 0) ? name : @"未命名轨迹";
    NSMutableArray *packed = [NSMutableArray arrayWithCapacity:coords.count];
    for (NSValue *v in coords) {
        CLLocationCoordinate2D c = [v MKCoordinateValue];
        [packed addObject:@[@(c.latitude), @(c.longitude)]];
    }
    double distMeters = [self computeDistanceForCoords:coords];

    NSMutableIndexSet *toRemove = [NSMutableIndexSet indexSet];
    for (NSUInteger i = 0; i < self.cachedRoutes.count; i++) {
        if ([self.cachedRoutes[i][@"name"] isEqualToString:cleanName]) {
            [toRemove addIndex:i];
        }
    }
    [self.cachedRoutes removeObjectsAtIndexes:toRemove];
    [self.cachedRoutes insertObject:@{
        @"name": cleanName,
        @"count": @(coords.count),
        @"distanceMeters": @(distMeters),
        @"coords": packed
    } atIndex:0];

    if (self.cachedRoutes.count > 30) {
        [self.cachedRoutes removeObjectsInRange:NSMakeRange(30, self.cachedRoutes.count - 30)];
    }
    [self persistRoutesToDisk];
}

- (void)deleteSavedRouteAtIndex:(NSUInteger)index {
    [self ensureRoutesLoaded];
    if (index >= self.cachedRoutes.count) return;
    [self.cachedRoutes removeObjectAtIndex:index];
    [self persistRoutesToDisk];
}

- (void)renameSavedRouteAtIndex:(NSUInteger)index toName:(NSString *)newName {
    NSString *clean = [newName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0) return;
    [self ensureRoutesLoaded];
    if (index >= self.cachedRoutes.count) return;
    NSMutableDictionary *item = [self.cachedRoutes[index] mutableCopy];
    item[@"name"] = clean;
    self.cachedRoutes[index] = [item copy];
    [self persistRoutesToDisk];
}

- (void)clearSavedRoutes {
    [self ensureRoutesLoaded];
    [self.cachedRoutes removeAllObjects];
    [[NSFileManager defaultManager] removeItemAtPath:[self routesFilePath] error:nil];
    [[self ud] removeObjectForKey:kLegacyRoutesStorageKey];
    [[self ud] synchronize];
}

#pragma mark - 长跑断点快照

- (void)saveRunCheckpoint:(NSDictionary *)snapshot {
    if (!snapshot) return;
    NSData *json = [NSJSONSerialization dataWithJSONObject:snapshot options:0 error:nil];
    if (json) {
        [json writeToFile:[self checkpointFilePath] atomically:YES];
    }
}

- (nullable NSDictionary *)loadRunCheckpoint {
    NSData *data = [NSData dataWithContentsOfFile:[self checkpointFilePath]];
    if (data.length == 0) return nil;
    id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    return [obj isKindOfClass:[NSDictionary class]] ? (NSDictionary *)obj : nil;
}

- (void)clearRunCheckpoint {
    [[NSFileManager defaultManager] removeItemAtPath:[self checkpointFilePath] error:nil];
}

#pragma mark - 偏好读写

- (BOOL)boolForKey:(NSString *)key defaultValue:(BOOL)defVal {
    return ([[self ud] objectForKey:key] != nil) ? [[self ud] boolForKey:key] : defVal;
}

- (NSInteger)integerForKey:(NSString *)key defaultValue:(NSInteger)defVal {
    return ([[self ud] objectForKey:key] != nil) ? [[self ud] integerForKey:key] : defVal;
}

- (double)doubleForKey:(NSString *)key defaultValue:(double)defVal {
    return ([[self ud] objectForKey:key] != nil) ? [[self ud] doubleForKey:key] : defVal;
}

- (BOOL)crosshairVisible { return [self boolForKey:kCrosshairVisibleKey defaultValue:YES]; }
- (void)setCrosshairVisible:(BOOL)v { [[self ud] setBool:v forKey:kCrosshairVisibleKey]; [[self ud] synchronize]; }

- (NSInteger)crosshairStyle { return [self integerForKey:kCrosshairStyleKey defaultValue:0]; }
- (void)setCrosshairStyle:(NSInteger)v { [[self ud] setInteger:v forKey:kCrosshairStyleKey]; [[self ud] synchronize]; }

- (NSInteger)mapStyle { return [self integerForKey:kMapStyleKey defaultValue:3]; }
- (void)setMapStyle:(NSInteger)v { [[self ud] setInteger:v forKey:kMapStyleKey]; [[self ud] synchronize]; }

- (BOOL)gcjConvertEnabled { return [self boolForKey:kGCJConvertKey defaultValue:YES]; }
- (void)setGcjConvertEnabled:(BOOL)v { [[self ud] setBool:v forKey:kGCJConvertKey]; [[self ud] synchronize]; }

- (BOOL)closedLoopEnabled { return [self boolForKey:kClosedLoopKey defaultValue:YES]; }
- (void)setClosedLoopEnabled:(BOOL)v { [[self ud] setBool:v forKey:kClosedLoopKey]; [[self ud] synchronize]; }

- (BOOL)trafficStopEnabled { return [self boolForKey:kTrafficStopKey defaultValue:YES]; }
- (void)setTrafficStopEnabled:(BOOL)v { [[self ud] setBool:v forKey:kTrafficStopKey]; [[self ud] synchronize]; }

- (NSInteger)configuredLaps { return [self integerForKey:kConfiguredLapsKey defaultValue:50]; }
- (void)setConfiguredLaps:(NSInteger)v { [[self ud] setInteger:v forKey:kConfiguredLapsKey]; [[self ud] synchronize]; }

- (NSInteger)transportMode { return [self integerForKey:kTransportModeKey defaultValue:1]; }
- (void)setTransportMode:(NSInteger)v { [[self ud] setInteger:v forKey:kTransportModeKey]; [[self ud] synchronize]; }

- (NSInteger)runnerProfile { return [self integerForKey:kRunnerProfileKey defaultValue:0]; }
- (void)setRunnerProfile:(NSInteger)v { [[self ud] setInteger:v forKey:kRunnerProfileKey]; [[self ud] synchronize]; }

- (double)preferredSpeedKmh { return [self doubleForKey:kPreferredSpeedKmhKey defaultValue:10.5]; }
- (void)setPreferredSpeedKmh:(double)v { [[self ud] setDouble:v forKey:kPreferredSpeedKmhKey]; [[self ud] synchronize]; }

- (BOOL)organicVariationEnabled { return [self boolForKey:kOrganicVariationKey defaultValue:YES]; }
- (void)setOrganicVariationEnabled:(BOOL)v { [[self ud] setBool:v forKey:kOrganicVariationKey]; [[self ud] synchronize]; }

- (BOOL)randomizeStartPointEnabled { return [self boolForKey:kRandomizeStartKey defaultValue:YES]; }
- (void)setRandomizeStartPointEnabled:(BOOL)v { [[self ud] setBool:v forKey:kRandomizeStartKey]; [[self ud] synchronize]; }

- (double)maxLateralDriftMeters { return [self doubleForKey:kMaxLateralDriftKey defaultValue:2.4]; }
- (void)setMaxLateralDriftMeters:(double)v { [[self ud] setDouble:v forKey:kMaxLateralDriftKey]; [[self ud] synchronize]; }

- (BOOL)backgroundKeepAliveEnabled { return [self boolForKey:kBgKeepAliveKey defaultValue:NO]; }
- (void)setBackgroundKeepAliveEnabled:(BOOL)v { [[self ud] setBool:v forKey:kBgKeepAliveKey]; [[self ud] synchronize]; }

- (BOOL)followRunnerEnabled { return [self boolForKey:kFollowRunnerKey defaultValue:YES]; }
- (void)setFollowRunnerEnabled:(BOOL)v { [[self ud] setBool:v forKey:kFollowRunnerKey]; [[self ud] synchronize]; }

- (double)singlePointAltitude { return [self doubleForKey:kSingleAltKey defaultValue:15.0]; }
- (void)setSinglePointAltitude:(double)v { [[self ud] setDouble:v forKey:kSingleAltKey]; [[self ud] synchronize]; }

- (double)singlePointAccuracy { return [self doubleForKey:kSingleAccKey defaultValue:6.5]; }
- (void)setSinglePointAccuracy:(double)v { [[self ud] setDouble:v forKey:kSingleAccKey]; [[self ud] synchronize]; }

- (NSInteger)singlePointJitterMode { return [self integerForKey:kSingleJitterKey defaultValue:1]; }
- (void)setSinglePointJitterMode:(NSInteger)v { [[self ud] setInteger:v forKey:kSingleJitterKey]; [[self ud] synchronize]; }

- (NSInteger)joystickSpeedMode { return [self integerForKey:kJoystickSpeedKey defaultValue:0]; }
- (void)setJoystickSpeedMode:(NSInteger)v { [[self ud] setInteger:v forKey:kJoystickSpeedKey]; [[self ud] synchronize]; }

- (double)joystickStepMeters { return [self doubleForKey:kJoystickStepKey defaultValue:10.0]; }
- (void)setJoystickStepMeters:(double)v { [[self ud] setDouble:v forKey:kJoystickStepKey]; [[self ud] synchronize]; }

- (BOOL)autoDarkMapEnabled { return [self boolForKey:kAutoDarkMapKey defaultValue:YES]; }
- (void)setAutoDarkMapEnabled:(BOOL)v { [[self ud] setBool:v forKey:kAutoDarkMapKey]; [[self ud] synchronize]; }

- (NSArray<NSString *> *)loadRecentSearches {
    NSArray *arr = [[self ud] arrayForKey:kRecentSearchKey];
    return arr ?: @[];
}

- (void)addRecentSearch:(NSString *)query {
    NSString *clean = [query stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (clean.length == 0) return;
    NSMutableArray *arr = [[self loadRecentSearches] mutableCopy];
    [arr removeObject:clean];
    [arr insertObject:clean atIndex:0];
    if (arr.count > 12) {
        [arr removeObjectsInRange:NSMakeRange(12, arr.count - 12)];
    }
    [[self ud] setObject:arr forKey:kRecentSearchKey];
    [[self ud] synchronize];
}

@end
