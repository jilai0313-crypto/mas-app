#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, FastTileMapStyle) {
    FastTileMapStyleTencentStandard = 0, // 腾讯高清标准（字体精致、操场清晰）
    FastTileMapStyleTencentMinimal = 1,  // 腾讯淡雅极简（国内直连现代极简风）
    FastTileMapStyleTencentDark = 2,     // 腾讯深色暗夜（暗黑极简风）
    FastTileMapStyleGaodeHD = 3,         // 高德 Retina 高清标准（默认）
    FastTileMapStyleGaodeSatellite = 4   // 高德高清卫星 + 路网标注
};

@class FastTileMapView;

@protocol FastTileMapViewDelegate <NSObject>
@optional
- (void)tileMapViewDidChangeRegion:(FastTileMapView *)mapView;
- (void)tileMapView:(FastTileMapView *)mapView didTapCoordinate:(CLLocationCoordinate2D)coordinate;
- (void)tileMapView:(FastTileMapView *)mapView didFailTileNetworkWithError:(NSError *)error;
@end

@interface FastTileMapView : UIView

@property (nonatomic, weak, nullable) id<FastTileMapViewDelegate> delegate;
@property (nonatomic, assign, readonly) CLLocationCoordinate2D centerCoordinate;
@property (nonatomic, assign, readonly) double zoomLevel; // 3.0 ~ 18.5
@property (nonatomic, assign) FastTileMapStyle mapStyle;
@property (nonatomic, assign) BOOL autoDarkMapEnabled;

- (void)setCenterCoordinate:(CLLocationCoordinate2D)coordinate zoomLevel:(double)zoom animated:(BOOL)animated;
- (void)setCenterCoordinate:(CLLocationCoordinate2D)coordinate animated:(BOOL)animated;
- (void)fitCoordinates:(NSArray<NSValue *> *)coordinates;

- (void)setUserGPSCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid;
- (void)setUserHeadingDegrees:(double)headingDegrees valid:(BOOL)valid;
- (void)setSelectedPinCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid;
- (void)setMovingRunnerCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid;
- (void)setRouteCoordinates:(nullable NSArray<NSValue *> *)coordinates;
- (void)setActualTrailCoordinates:(nullable NSArray<NSValue *> *)coordinates;
- (void)setWaypointCoordinates:(nullable NSArray<NSValue *> *)coordinates;

/// 单次合批更新跑者坐标、GPS、朝向与实际轨迹（减少 75% 重绘开销）
- (void)updateRunnerCoordinate:(CLLocationCoordinate2D)runnerCoord
                       userGPS:(CLLocationCoordinate2D)gpsCoord
                       heading:(double)headingDegrees
                   actualTrail:(nullable NSArray<NSValue *> *)trail;

- (MKCoordinateRegion)currentMKRegion;

@end

NS_ASSUME_NONNULL_END
