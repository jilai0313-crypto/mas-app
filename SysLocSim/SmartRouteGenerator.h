#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>
#import <MapKit/MapKit.h>
#import "RouteSimEngine.h"

NS_ASSUME_NONNULL_BEGIN

@interface SmartRouteResult : NSObject
@property (nonatomic, copy) NSArray<NSValue *> *coordinates;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, assign) BOOL closedLoop;
@property (nonatomic, assign) NSInteger suggestedLaps; // 0 表示保持默认或 1 圈
@property (nonatomic, assign) BOOL hasSuggestedTransportMode;
@property (nonatomic, assign) RouteTransportMode suggestedTransportMode;
@end

@interface SmartRouteGenerator : NSObject

/// 根据用户自然语言描述（如「3公里 沿路环线」「5km 操场」「2km 折返」「去奥林匹克公园」「3公里 爱心轨迹」）自动生成路线
+ (void)generateRouteFromPrompt:(NSString *)prompt
                         center:(CLLocationCoordinate2D)center
                   searchRegion:(MKCoordinateRegion)region
                defaultSpeedMPS:(double)defaultSpeedMPS
                     completion:(void (^)(SmartRouteResult * _Nullable result, NSError * _Nullable error))completion;

@end

NS_ASSUME_NONNULL_END
