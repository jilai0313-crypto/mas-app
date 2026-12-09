#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 全局地点关键词搜索面板（支持 MKLocalSearch POI 搜索、最近搜索记录与经纬度直达）
@interface PlaceSearchSheetViewController : UIViewController

@property (nonatomic, assign) MKCoordinateRegion searchRegion;
@property (nonatomic, assign) BOOL gcjConvertEnabled;
@property (nonatomic, copy, nullable) void (^onSelectCoordinate)(CLLocationCoordinate2D mapCoord, NSString *displayName, BOOL lockImmediately);

@end

NS_ASSUME_NONNULL_END
