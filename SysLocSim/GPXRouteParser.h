#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface GPXRouteParser : NSObject

/// 解析 GPX（trkpt/rtept/wpt）、KML（coordinates）、GeoJSON（LineString/FeatureCollection）或 CSV/TXT 轨迹文件
+ (NSArray<NSValue *> *)parseCoordinatesFromFileURL:(NSURL *)fileURL
                                    sourceIsWGS84:(BOOL)sourceIsWGS84
                                            error:(NSError * _Nullable * _Nullable)error;

/// 导出为标准 GPX 1.1 字符串（可选将地图 GCJ-02 坐标转为标准 WGS-84）
+ (NSString *)gpxStringFromMapCoordinates:(NSArray<NSValue *> *)coords
                                routeName:(nullable NSString *)routeName
                       convertGCJ02ToWGS84:(BOOL)convertGCJ02ToWGS84;

/// 使用 Douglas-Peucker 算法智能抽稀大轨迹（完整保留拐点与弯道弧线）
+ (NSArray<NSValue *> *)simplifyCoordinates:(NSArray<NSValue *> *)coords
                                  maxPoints:(NSUInteger)maxPoints;

@end

NS_ASSUME_NONNULL_END
