#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface GPXRouteParser : NSObject

/// 解析 GPX（trkpt/rtept/wpt）或纯文本 CSV（每行 lat,lon）轨迹文件
+ (NSArray<NSValue *> *)parseCoordinatesFromFileURL:(NSURL *)fileURL
                                    sourceIsWGS84:(BOOL)sourceIsWGS84
                                            error:(NSError * _Nullable * _Nullable)error;

/// 使用 Douglas-Peucker 算法智能抽稀大轨迹（完整保留拐点与弯道弧线）
+ (NSArray<NSValue *> *)simplifyCoordinates:(NSArray<NSValue *> *)coords
                                  maxPoints:(NSUInteger)maxPoints;

@end

NS_ASSUME_NONNULL_END
