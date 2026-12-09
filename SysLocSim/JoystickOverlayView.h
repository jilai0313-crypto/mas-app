#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@protocol JoystickOverlayDelegate <NSObject>
@optional
- (void)joystickDidMoveWithEastMeters:(double)eastMeters
                          northMeters:(double)northMeters
                             speedMPS:(double)speedMPS
                        courseDegrees:(double)courseDegrees;
@end

/// 虚拟摇杆与四向微调控制面板（支持实时拖拽连续移动与 5m/20m 单步精调）
@interface JoystickOverlayView : UIView

@property (nonatomic, weak, nullable) id<JoystickOverlayDelegate> delegate;
@property (nonatomic, assign) NSInteger speedTierIndex; // 0: 步行 1.4, 1: 慢跑 2.8, 2: 骑行 5.5, 3: 驾车 12.0
@property (nonatomic, assign) double nudgeStepMeters;   // 默认 10m

- (void)stopJoystickTimer;

@end

NS_ASSUME_NONNULL_END
