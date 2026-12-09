#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@interface CoordTransform : NSObject

+ (BOOL)isOutOfChina:(CLLocationCoordinate2D)coord;
+ (CLLocationCoordinate2D)wgs84ToGcj02:(CLLocationCoordinate2D)wgs;
+ (CLLocationCoordinate2D)gcj02ToWgs84:(CLLocationCoordinate2D)gcj;
+ (CLLocationCoordinate2D)bd09ToGcj02:(CLLocationCoordinate2D)bd;
+ (CLLocationCoordinate2D)bd09ToWgs84:(CLLocationCoordinate2D)bd;

@end

NS_ASSUME_NONNULL_END
