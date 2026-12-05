#import "CoordTransform.h"
#import <math.h>

static const double kA = 6378245.0;
static const double kEE = 0.00669342162296594323;
static const double kXPi = M_PI * 3000.0 / 180.0;

@implementation CoordTransform

+ (BOOL)isOutOfChina:(CLLocationCoordinate2D)coord {
    if (coord.longitude < 72.004 || coord.longitude > 137.8347) {
        return YES;
    }
    if (coord.latitude < 0.8293 || coord.latitude > 55.8271) {
        return YES;
    }
    return NO;
}

+ (double)transformLatWithX:(double)x y:(double)y {
    double ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(fabs(x));
    ret += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    ret += (20.0 * sin(y * M_PI) + 40.0 * sin(y / 3.0 * M_PI)) * 2.0 / 3.0;
    ret += (160.0 * sin(y / 12.0 * M_PI) + 320.0 * sin(y * M_PI / 30.0)) * 2.0 / 3.0;
    return ret;
}

+ (double)transformLonWithX:(double)x y:(double)y {
    double ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(fabs(x));
    ret += (20.0 * sin(6.0 * x * M_PI) + 20.0 * sin(2.0 * x * M_PI)) * 2.0 / 3.0;
    ret += (20.0 * sin(x * M_PI) + 40.0 * sin(x / 3.0 * M_PI)) * 2.0 / 3.0;
    ret += (150.0 * sin(x / 12.0 * M_PI) + 300.0 * sin(x / 30.0 * M_PI)) * 2.0 / 3.0;
    return ret;
}

+ (CLLocationCoordinate2D)wgs84ToGcj02:(CLLocationCoordinate2D)wgs {
    if ([self isOutOfChina:wgs]) {
        return wgs;
    }
    double dLat = [self transformLatWithX:wgs.longitude - 105.0 y:wgs.latitude - 35.0];
    double dLon = [self transformLonWithX:wgs.longitude - 105.0 y:wgs.latitude - 35.0];
    double radLat = wgs.latitude / 180.0 * M_PI;
    double magic = sin(radLat);
    magic = 1.0 - kEE * magic * magic;
    double sqrtMagic = sqrt(magic);
    dLat = (dLat * 180.0) / ((kA * (1.0 - kEE)) / (magic * sqrtMagic) * M_PI);
    dLon = (dLon * 180.0) / (kA / sqrtMagic * cos(radLat) * M_PI);
    return CLLocationCoordinate2DMake(wgs.latitude + dLat, wgs.longitude + dLon);
}

+ (CLLocationCoordinate2D)gcj02ToWgs84:(CLLocationCoordinate2D)gcj {
    if ([self isOutOfChina:gcj]) {
        return gcj;
    }
    // 迭代求解高精度 WGS-84 反算（误差 < 0.01 米）
    CLLocationCoordinate2D wgs = gcj;
    for (int i = 0; i < 6; i++) {
        CLLocationCoordinate2D tmp = [self wgs84ToGcj02:wgs];
        double dLat = tmp.latitude - gcj.latitude;
        double dLon = tmp.longitude - gcj.longitude;
        wgs.latitude -= dLat;
        wgs.longitude -= dLon;
        if (fabs(dLat) < 1e-8 && fabs(dLon) < 1e-8) {
            break;
        }
    }
    return wgs;
}

+ (CLLocationCoordinate2D)bd09ToGcj02:(CLLocationCoordinate2D)bd {
    double x = bd.longitude - 0.0065;
    double y = bd.latitude - 0.006;
    double z = sqrt(x * x + y * y) - 0.00002 * sin(y * kXPi);
    double theta = atan2(y, x) - 0.000003 * cos(x * kXPi);
    return CLLocationCoordinate2DMake(z * sin(theta), z * cos(theta));
}

+ (CLLocationCoordinate2D)bd09ToWgs84:(CLLocationCoordinate2D)bd {
    CLLocationCoordinate2D gcj = [self bd09ToGcj02:bd];
    return [self gcj02ToWgs84:gcj];
}

@end
