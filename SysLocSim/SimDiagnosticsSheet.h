#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

/// 定位生效自检仪面板（实时检测 CLSimulationManager、精确位置权限、后台保活与注入/回读坐标误差）
@interface SimDiagnosticsSheetViewController : UIViewController

@property (nonatomic, strong, nullable) CLLocation *latestSystemLocation;
@property (nonatomic, copy, nullable) void (^onRequestStopSimulation)(void);
@property (nonatomic, copy, nullable) void (^onRequestRefreshLocation)(void);

- (void)refreshWithSystemLocation:(nullable CLLocation *)loc;

@end

NS_ASSUME_NONNULL_END
