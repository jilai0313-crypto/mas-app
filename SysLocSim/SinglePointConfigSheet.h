#import <UIKit/UIKit.h>
#import "LocationSimEngine.h"

NS_ASSUME_NONNULL_BEGIN

/// 单点定位高级参数与场景预设面板（海拔、水平精度、微漂/漫步模式、暗黑底图联动）
@interface SinglePointConfigSheetViewController : UIViewController

@property (nonatomic, copy, nullable) void (^onSettingsChanged)(double altitude, double accuracy, LocationJitterMode jitterMode, BOOL autoDarkMap);

@end

NS_ASSUME_NONNULL_END
