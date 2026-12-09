#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

NS_ASSUME_NONNULL_BEGIN

/// Gemini 现代极光美学色彩与排版系统（全自动适配浅色/深色模式）
@interface GeminiTheme : NSObject

+ (UIColor *)accentBlue;
+ (UIColor *)accentIndigo;
+ (UIColor *)accentViolet;
+ (UIColor *)accentCyan;
+ (UIColor *)accentEmerald;
+ (UIColor *)accentCoral;
+ (UIColor *)accentRose;

+ (UIColor *)sheetCanvasColor;
+ (UIColor *)cardSurfaceColor;
+ (UIColor *)glassTintColor;
+ (UIColor *)innerSurfaceColor;
+ (UIColor *)chipInactiveBackground;
+ (UIColor *)borderHighlightColor;
+ (UIColor *)textPrimaryColor;
+ (UIColor *)textSecondaryColor;

+ (NSArray *)primaryGradientCGColors;   // Gemini Blue -> Indigo -> Violet
+ (NSArray *)runningGradientCGColors;   // Coral -> Rose
+ (NSArray *)progressGradientCGColors;  // Cyan -> Blue -> Violet

@end

/// 带缓存 shadowPath 的硬件加速毛玻璃悬浮容器（拖拽/展开动画零离屏渲染）
@interface GeminiGlassView : UIView

@property (nonatomic, strong, readonly) UIView *contentView;
@property (nonatomic, assign) CGFloat cornerRadius;
@property (nonatomic, assign) BOOL elevated;

- (instancetype)initWithCornerRadius:(CGFloat)radius elevated:(BOOL)elevated;

@end

/// Gemini 极光渐变主按钮（带弹性按压缩放与丝滑配色过渡）
@interface GeminiGradientButton : UIButton

@property (nonatomic, copy) NSArray *gradientCGColors; // CGColorRef array

- (void)setGradientCGColors:(NSArray *)colors animated:(BOOL)animated;

@end

/// 丝滑弹簧滑块分段胶囊（替代传统 UISegmentedControl）
@interface GeminiSegmentedPill : UIControl

@property (nonatomic, assign) NSInteger selectedSegmentIndex;

- (instancetype)initWithTitles:(NSArray<NSString *> *)titles
                   symbolNames:(nullable NSArray<NSString *> *)symbolNames;
- (void)setSelectedSegmentIndex:(NSInteger)index animated:(BOOL)animated;

@end

/// 零 AutoLayout 抖动的 GPU 图层渐变进度条
@interface GeminiProgressBar : UIView

@property (nonatomic, assign) CGFloat progress; // 0.0 ~ 1.0
@property (nonatomic, copy) NSArray *gradientCGColors;

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;

@end

/// 带呼吸脉冲光点的状态胶囊
@interface GeminiSparkleBadge : UIView

- (void)setText:(NSString *)text accentColor:(UIColor *)color pulsing:(BOOL)pulsing;

@end

/// 苹果风悬浮圆形图标按钮（支持右上角实时状态小圆点，42x42pt）
@interface GeminiCircleIconButton : UIButton

@property (nonatomic, assign) BOOL showStatusDot;
@property (nonatomic, strong, nullable) UIColor *statusDotColor;

- (instancetype)initWithSymbolName:(NSString *)symbolName pointSize:(CGFloat)pointSize;
- (void)setSymbolName:(NSString *)symbolName pointSize:(CGFloat)pointSize;

@end

/// 为任意 UIButton 绑定轻盈的按压缩放弹簧反馈
@interface UIButton (GeminiTactile)
- (void)gemini_enableSpringTapFeedback;
@end

NS_ASSUME_NONNULL_END
