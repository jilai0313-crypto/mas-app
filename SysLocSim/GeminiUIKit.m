#import "GeminiUIKit.h"
#import <objc/runtime.h>

#pragma mark - GeminiTheme

static UIColor *GeminiDynColor(UIColor *light, UIColor *dark) {
    return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull tc) {
        return (tc.userInterfaceStyle == UIUserInterfaceStyleDark) ? dark : light;
    }];
}

@implementation GeminiTheme

+ (UIColor *)accentBlue {
    return GeminiDynColor([UIColor colorWithRed:0.259 green:0.522 blue:0.957 alpha:1.0],
                          [UIColor colorWithRed:0.400 green:0.616 blue:0.965 alpha:1.0]);
}

+ (UIColor *)accentIndigo {
    return GeminiDynColor([UIColor colorWithRed:0.357 green:0.298 blue:0.961 alpha:1.0],
                          [UIColor colorWithRed:0.478 green:0.443 blue:0.980 alpha:1.0]);
}

+ (UIColor *)accentViolet {
    return GeminiDynColor([UIColor colorWithRed:0.608 green:0.447 blue:0.796 alpha:1.0],
                          [UIColor colorWithRed:0.702 green:0.533 blue:0.980 alpha:1.0]);
}

+ (UIColor *)accentCyan {
    return GeminiDynColor([UIColor colorWithRed:0.024 green:0.714 blue:0.831 alpha:1.0],
                          [UIColor colorWithRed:0.133 green:0.827 blue:0.933 alpha:1.0]);
}

+ (UIColor *)accentEmerald {
    return GeminiDynColor([UIColor colorWithRed:0.063 green:0.725 blue:0.506 alpha:1.0],
                          [UIColor colorWithRed:0.204 green:0.827 blue:0.600 alpha:1.0]);
}

+ (UIColor *)accentCoral {
    return GeminiDynColor([UIColor colorWithRed:0.976 green:0.451 blue:0.086 alpha:1.0],
                          [UIColor colorWithRed:0.984 green:0.573 blue:0.235 alpha:1.0]);
}

+ (UIColor *)accentRose {
    return GeminiDynColor([UIColor colorWithRed:0.925 green:0.286 blue:0.600 alpha:1.0],
                          [UIColor colorWithRed:0.957 green:0.447 blue:0.714 alpha:1.0]);
}

+ (UIColor *)sheetCanvasColor {
    return GeminiDynColor([UIColor colorWithRed:0.961 green:0.965 blue:0.980 alpha:1.0],
                          [UIColor colorWithRed:0.067 green:0.075 blue:0.094 alpha:1.0]);
}

+ (UIColor *)cardSurfaceColor {
    return GeminiDynColor([UIColor colorWithRed:1.000 green:1.000 blue:1.000 alpha:1.0],
                          [UIColor colorWithRed:0.110 green:0.122 blue:0.149 alpha:1.0]);
}

+ (UIColor *)glassTintColor {
    return GeminiDynColor([UIColor colorWithRed:1.000 green:1.000 blue:1.000 alpha:0.84],
                          [UIColor colorWithRed:0.106 green:0.118 blue:0.145 alpha:0.84]);
}

+ (UIColor *)innerSurfaceColor {
    return GeminiDynColor([UIColor colorWithRed:0.941 green:0.957 blue:0.980 alpha:0.86],
                          [UIColor colorWithRed:0.157 green:0.165 blue:0.188 alpha:0.84]);
}

+ (UIColor *)chipInactiveBackground {
    return GeminiDynColor([UIColor colorWithRed:0.925 green:0.945 blue:0.976 alpha:0.82],
                          [UIColor colorWithRed:0.176 green:0.188 blue:0.216 alpha:0.82]);
}

+ (UIColor *)borderHighlightColor {
    return GeminiDynColor([UIColor colorWithWhite:1.0 alpha:0.78],
                          [UIColor colorWithWhite:1.0 alpha:0.13]);
}

+ (UIColor *)textPrimaryColor {
    return GeminiDynColor([UIColor colorWithRed:0.122 green:0.122 blue:0.122 alpha:1.0],
                          [UIColor colorWithRed:0.910 green:0.918 blue:0.933 alpha:1.0]);
}

+ (UIColor *)textSecondaryColor {
    return GeminiDynColor([UIColor colorWithRed:0.373 green:0.388 blue:0.408 alpha:1.0],
                          [UIColor colorWithRed:0.620 green:0.643 blue:0.678 alpha:1.0]);
}

+ (NSArray *)primaryGradientCGColors {
    return @[
        (id)[UIColor colorWithRed:0.357 green:0.298 blue:0.961 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.424 green:0.298 blue:0.902 alpha:1.0].CGColor
    ];
}

+ (NSArray *)runningGradientCGColors {
    return @[
        (id)[UIColor colorWithRed:0.976 green:0.451 blue:0.086 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.925 green:0.286 blue:0.600 alpha:1.0].CGColor
    ];
}

+ (NSArray *)progressGradientCGColors {
    return @[
        (id)[UIColor colorWithRed:0.024 green:0.714 blue:0.831 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.259 green:0.522 blue:0.957 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.608 green:0.447 blue:0.796 alpha:1.0].CGColor
    ];
}

@end

#pragma mark - GeminiGlassView

@interface GeminiGlassView ()
@property (nonatomic, strong) UIView *clipContainer;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIView *tintOverlay;
@property (nonatomic, strong, readwrite) UIView *contentView;
@property (nonatomic, assign) CGRect lastShadowBounds;
@end

@implementation GeminiGlassView

- (instancetype)initWithCornerRadius:(CGFloat)radius elevated:(BOOL)elevated {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _cornerRadius = radius;
        _elevated = elevated;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];

        _clipContainer = [[UIView alloc] init];
        _clipContainer.translatesAutoresizingMaskIntoConstraints = NO;
        _clipContainer.layer.cornerRadius = radius;
        _clipContainer.layer.cornerCurve = kCACornerCurveContinuous;
        _clipContainer.clipsToBounds = YES;
        _clipContainer.layer.borderWidth = 0.75;
        [self addSubview:_clipContainer];

        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
        _blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
        _blurView.translatesAutoresizingMaskIntoConstraints = NO;
        [_clipContainer addSubview:_blurView];

        _tintOverlay = [[UIView alloc] init];
        _tintOverlay.translatesAutoresizingMaskIntoConstraints = NO;
        _tintOverlay.userInteractionEnabled = NO;
        [_clipContainer addSubview:_tintOverlay];

        _contentView = [[UIView alloc] init];
        _contentView.translatesAutoresizingMaskIntoConstraints = NO;
        _contentView.backgroundColor = [UIColor clearColor];
        [_clipContainer addSubview:_contentView];

        [NSLayoutConstraint activateConstraints:@[
            [_clipContainer.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_clipContainer.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
            [_clipContainer.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_clipContainer.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],

            [_blurView.topAnchor constraintEqualToAnchor:_clipContainer.topAnchor],
            [_blurView.leadingAnchor constraintEqualToAnchor:_clipContainer.leadingAnchor],
            [_blurView.trailingAnchor constraintEqualToAnchor:_clipContainer.trailingAnchor],
            [_blurView.bottomAnchor constraintEqualToAnchor:_clipContainer.bottomAnchor],

            [_tintOverlay.topAnchor constraintEqualToAnchor:_clipContainer.topAnchor],
            [_tintOverlay.leadingAnchor constraintEqualToAnchor:_clipContainer.leadingAnchor],
            [_tintOverlay.trailingAnchor constraintEqualToAnchor:_clipContainer.trailingAnchor],
            [_tintOverlay.bottomAnchor constraintEqualToAnchor:_clipContainer.bottomAnchor],

            [_contentView.topAnchor constraintEqualToAnchor:_clipContainer.topAnchor],
            [_contentView.leadingAnchor constraintEqualToAnchor:_clipContainer.leadingAnchor],
            [_contentView.trailingAnchor constraintEqualToAnchor:_clipContainer.trailingAnchor],
            [_contentView.bottomAnchor constraintEqualToAnchor:_clipContainer.bottomAnchor]
        ]];

        if (elevated) {
            self.layer.shadowColor = [UIColor colorWithRed:0.06 green:0.10 blue:0.20 alpha:1.0].CGColor;
            self.layer.shadowOpacity = 0.14;
            self.layer.shadowRadius = 18.0;
            self.layer.shadowOffset = CGSizeMake(0.0, 8.0);
            self.layer.masksToBounds = NO;
        }
        [self refreshDynamicColors];
    }
    return self;
}

- (void)refreshDynamicColors {
    self.tintOverlay.backgroundColor = [GeminiTheme glassTintColor];
    self.clipContainer.layer.borderColor = [GeminiTheme borderHighlightColor].CGColor;
    if (self.elevated) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        self.layer.shadowOpacity = isDark ? 0.34 : 0.13;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self refreshDynamicColors];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.elevated && !CGRectEqualToRect(self.bounds, self.lastShadowBounds) && self.bounds.size.width > 1 && self.bounds.size.height > 1) {
        self.lastShadowBounds = self.bounds;
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:self.cornerRadius];
        self.layer.shadowPath = path.CGPath;
    }
}

@end

#pragma mark - GeminiGradientButton

@interface GeminiGradientButton ()
@property (nonatomic, strong) CAGradientLayer *bgGradientLayer;
@property (nonatomic, strong) CALayer *topHighlightLayer;
@end

@implementation GeminiGradientButton

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        _bgGradientLayer = [CAGradientLayer layer];
        _bgGradientLayer.startPoint = CGPointMake(0.0, 0.25);
        _bgGradientLayer.endPoint = CGPointMake(1.0, 0.75);
        _bgGradientLayer.colors = [GeminiTheme primaryGradientCGColors];
        [self.layer insertSublayer:_bgGradientLayer atIndex:0];

        _topHighlightLayer = [CALayer layer];
        _topHighlightLayer.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20].CGColor;
        [self.layer addSublayer:_topHighlightLayer];

        [self setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self setTitleColor:[[UIColor whiteColor] colorWithAlphaComponent:0.8] forState:UIControlStateHighlighted];
        [self gemini_enableSpringTapFeedback];
    }
    return self;
}

- (void)setGradientCGColors:(NSArray *)colors {
    [self setGradientCGColors:colors animated:NO];
}

- (void)setGradientCGColors:(NSArray *)colors animated:(BOOL)animated {
    _gradientCGColors = [colors copy];
    if (animated) {
        CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"colors"];
        anim.fromValue = self.bgGradientLayer.presentationLayer.colors ?: self.bgGradientLayer.colors;
        anim.toValue = colors;
        anim.duration = 0.28;
        anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [self.bgGradientLayer addAnimation:anim forKey:@"geminiGradColor"];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bgGradientLayer.colors = colors;
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.bgGradientLayer.frame = self.bounds;
    self.topHighlightLayer.frame = CGRectMake(0, 0, self.bounds.size.width, 0.75);
    [CATransaction commit];
}

@end

#pragma mark - GeminiSegmentedPill

@interface GeminiSegmentedPill ()
@property (nonatomic, strong) UIView *thumbView;
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@property (nonatomic, assign) CGRect lastLayoutBounds;
@end

@implementation GeminiSegmentedPill

- (instancetype)initWithTitles:(NSArray<NSString *> *)titles
                   symbolNames:(nullable NSArray<NSString *> *)symbolNames {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [GeminiTheme innerSurfaceColor];
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = NO;

        _thumbView = [[UIView alloc] init];
        _thumbView.userInteractionEnabled = NO;
        _thumbView.layer.cornerCurve = kCACornerCurveContinuous;
        _thumbView.layer.shadowColor = [UIColor colorWithRed:0.12 green:0.18 blue:0.35 alpha:1.0].CGColor;
        _thumbView.layer.shadowOpacity = 0.12;
        _thumbView.layer.shadowRadius = 6.0;
        _thumbView.layer.shadowOffset = CGSizeMake(0, 2.0);
        [self addSubview:_thumbView];

        _buttons = [NSMutableArray arrayWithCapacity:titles.count];
        UIStackView *stack = [[UIStackView alloc] init];
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        stack.axis = UILayoutConstraintAxisHorizontal;
        stack.distribution = UIStackViewDistributionFillEqually;
        stack.spacing = 2.0;
        [self addSubview:stack];

        [NSLayoutConstraint activateConstraints:@[
            [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:3.0],
            [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:3.0],
            [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-3.0],
            [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-3.0]
        ]];

        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:11.5 weight:UIImageSymbolWeightSemibold];
        for (NSUInteger i = 0; i < titles.count; i++) {
            UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
            btn.tag = (NSInteger)i;
            [btn setTitle:titles[i] forState:UIControlStateNormal];
            btn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
            btn.titleLabel.adjustsFontSizeToFitWidth = YES;
            btn.titleLabel.minimumScaleFactor = 0.82;
            if (symbolNames && i < symbolNames.count && symbolNames[i].length > 0) {
                UIImage *img = [UIImage systemImageNamed:symbolNames[i] withConfiguration:symCfg];
                if (img) {
                    [btn setImage:img forState:UIControlStateNormal];
                    btn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
                }
            }
            [btn addTarget:self action:@selector(segmentTapped:) forControlEvents:UIControlEventTouchUpInside];
            [_buttons addObject:btn];
            [stack addArrangedSubview:btn];
        }

        _selectedSegmentIndex = 0;
        [self refreshAppearance];
    }
    return self;
}

- (void)refreshAppearance {
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    self.backgroundColor = [GeminiTheme innerSurfaceColor];
    self.thumbView.backgroundColor = isDark
        ? [UIColor colorWithRed:0.24 green:0.26 blue:0.31 alpha:1.0]
        : [UIColor whiteColor];
    self.thumbView.layer.shadowOpacity = isDark ? 0.28 : 0.11;

    UIColor *activeColor = [GeminiTheme accentBlue];
    UIColor *inactiveColor = [GeminiTheme textSecondaryColor];
    for (NSUInteger i = 0; i < self.buttons.count; i++) {
        BOOL sel = ((NSInteger)i == self.selectedSegmentIndex);
        UIButton *btn = self.buttons[i];
        [btn setTitleColor:(sel ? activeColor : inactiveColor) forState:UIControlStateNormal];
        btn.tintColor = sel ? activeColor : inactiveColor;
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self refreshAppearance];
        }
    }
}

- (void)segmentTapped:(UIButton *)sender {
    if (sender.tag == self.selectedSegmentIndex) return;
    [self setSelectedSegmentIndex:sender.tag animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)setSelectedSegmentIndex:(NSInteger)index {
    [self setSelectedSegmentIndex:index animated:NO];
}

- (void)setSelectedSegmentIndex:(NSInteger)index animated:(BOOL)animated {
    if (self.buttons.count == 0) return;
    _selectedSegmentIndex = MAX(0, MIN((NSInteger)self.buttons.count - 1, index));
    if (animated && self.bounds.size.width > 1.0) {
        [UIView animateWithDuration:0.34
                              delay:0.0
             usingSpringWithDamping:0.80
              initialSpringVelocity:0.35
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:^{
            [self positionThumbForCurrentIndex];
            [self refreshAppearance];
        } completion:nil];
    } else {
        [self positionThumbForCurrentIndex];
        [self refreshAppearance];
    }
}

- (void)positionThumbForCurrentIndex {
    if (self.buttons.count == 0 || self.bounds.size.width <= 6.0) return;
    CGFloat inset = 3.0;
    CGFloat totalW = self.bounds.size.width - inset * 2.0;
    CGFloat segW = totalW / (CGFloat)self.buttons.count;
    CGFloat h = self.bounds.size.height - inset * 2.0;
    CGRect target = CGRectMake(inset + segW * self.selectedSegmentIndex, inset, segW, h);
    self.thumbView.frame = target;
    self.thumbView.layer.cornerRadius = MAX(8.0, h * 0.5);
    self.thumbView.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.thumbView.bounds cornerRadius:self.thumbView.layer.cornerRadius].CGPath;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (!CGRectEqualToRect(self.bounds, self.lastLayoutBounds)) {
        self.lastLayoutBounds = self.bounds;
        self.layer.cornerRadius = self.bounds.size.height * 0.5;
        [self positionThumbForCurrentIndex];
    }
}

@end

#pragma mark - GeminiProgressBar

@interface GeminiProgressBar ()
@property (nonatomic, strong) CAGradientLayer *fillLayer;
@end

@implementation GeminiProgressBar

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [[UIColor tertiarySystemFillColor] colorWithAlphaComponent:0.85];
        self.clipsToBounds = YES;

        _progress = 0.02;
        _fillLayer = [CAGradientLayer layer];
        _fillLayer.startPoint = CGPointMake(0.0, 0.5);
        _fillLayer.endPoint = CGPointMake(1.0, 0.5);
        _fillLayer.colors = [GeminiTheme progressGradientCGColors];
        [self.layer addSublayer:_fillLayer];
    }
    return self;
}

- (void)setGradientCGColors:(NSArray *)gradientCGColors {
    _gradientCGColors = [gradientCGColors copy];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fillLayer.colors = gradientCGColors;
    [CATransaction commit];
}

- (void)setProgress:(CGFloat)progress {
    [self setProgress:progress animated:NO];
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    _progress = fmax(0.02, fmin(1.0, progress));
    [self updateFillFrameAnimated:animated];
}

- (void)updateFillFrameAnimated:(BOOL)animated {
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    if (w < 1.0 || h < 1.0) return;
    CGRect target = CGRectMake(0, 0, MAX(h, w * self.progress), h);
    [CATransaction begin];
    if (animated) {
        [CATransaction setAnimationDuration:0.26];
        [CATransaction setAnimationTimingFunction:[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    } else {
        [CATransaction setDisableActions:YES];
    }
    self.fillLayer.frame = target;
    self.fillLayer.cornerRadius = h * 0.5;
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = self.bounds.size.height * 0.5;
    [self updateFillFrameAnimated:NO];
}

@end

#pragma mark - GeminiSparkleBadge

@interface GeminiSparkleBadge ()
@property (nonatomic, strong) UIView *pulseRing;
@property (nonatomic, strong) UIView *dotView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, assign) BOOL isPulsing;
@end

@implementation GeminiSparkleBadge

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerRadius = 13.0;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        _pulseRing = [[UIView alloc] init];
        _pulseRing.translatesAutoresizingMaskIntoConstraints = NO;
        _pulseRing.layer.cornerRadius = 6.0;
        _pulseRing.alpha = 0.0;
        [self addSubview:_pulseRing];

        _dotView = [[UIView alloc] init];
        _dotView.translatesAutoresizingMaskIntoConstraints = NO;
        _dotView.layer.cornerRadius = 3.5;
        [self addSubview:_dotView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.translatesAutoresizingMaskIntoConstraints = NO;
        _titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
        [self addSubview:_titleLabel];

        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:26.0],

            [_pulseRing.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:7.5],
            [_pulseRing.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_pulseRing.widthAnchor constraintEqualToConstant:12.0],
            [_pulseRing.heightAnchor constraintEqualToConstant:12.0],

            [_dotView.centerXAnchor constraintEqualToAnchor:_pulseRing.centerXAnchor],
            [_dotView.centerYAnchor constraintEqualToAnchor:_pulseRing.centerYAnchor],
            [_dotView.widthAnchor constraintEqualToConstant:7.0],
            [_dotView.heightAnchor constraintEqualToConstant:7.0],

            [_titleLabel.leadingAnchor constraintEqualToAnchor:_pulseRing.trailingAnchor constant:5.0],
            [_titleLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10.0],
            [_titleLabel.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]
        ]];
    }
    return self;
}

- (void)setText:(NSString *)text accentColor:(UIColor *)color pulsing:(BOOL)pulsing {
    self.titleLabel.text = text;
    self.titleLabel.textColor = color;
    self.dotView.backgroundColor = color;
    self.pulseRing.backgroundColor = [color colorWithAlphaComponent:0.35];
    self.backgroundColor = [color colorWithAlphaComponent:0.13];

    if (pulsing && !self.isPulsing) {
        self.isPulsing = YES;
        self.pulseRing.alpha = 1.0;
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @0.75;
        scale.toValue = @1.65;

        CABasicAnimation *opacity = [CABasicAnimation animationWithKeyPath:@"opacity"];
        opacity.fromValue = @0.85;
        opacity.toValue = @0.0;

        CAAnimationGroup *group = [CAAnimationGroup animation];
        group.animations = @[scale, opacity];
        group.duration = 1.5;
        group.repeatCount = HUGE_VALF;
        group.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        group.removedOnCompletion = NO;
        [self.pulseRing.layer addAnimation:group forKey:@"geminiPulse"];
    } else if (!pulsing && self.isPulsing) {
        self.isPulsing = NO;
        [self.pulseRing.layer removeAnimationForKey:@"geminiPulse"];
        self.pulseRing.alpha = 0.0;
    }
}

@end

#pragma mark - GeminiCircleIconButton

@interface GeminiCircleIconButton ()
@property (nonatomic, strong) UIView *statusDotView;
@end

@implementation GeminiCircleIconButton

- (instancetype)initWithSymbolName:(NSString *)symbolName pointSize:(CGFloat)pointSize {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.borderWidth = 0.75;
        self.layer.shadowColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.18 alpha:1.0].CGColor;
        self.layer.shadowRadius = 12.0;
        self.layer.shadowOffset = CGSizeMake(0.0, 4.0);
        self.layer.masksToBounds = NO;
        self.tintColor = [GeminiTheme textPrimaryColor];

        _statusDotView = [[UIView alloc] init];
        _statusDotView.translatesAutoresizingMaskIntoConstraints = NO;
        _statusDotView.layer.cornerRadius = 4.5;
        _statusDotView.layer.borderWidth = 1.5;
        _statusDotView.userInteractionEnabled = NO;
        _statusDotView.hidden = YES;
        [self addSubview:_statusDotView];

        [NSLayoutConstraint activateConstraints:@[
            [_statusDotView.topAnchor constraintEqualToAnchor:self.topAnchor constant:2.0],
            [_statusDotView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-2.0],
            [_statusDotView.widthAnchor constraintEqualToConstant:9.0],
            [_statusDotView.heightAnchor constraintEqualToConstant:9.0]
        ]];

        [self setSymbolName:symbolName pointSize:pointSize];
        [self refreshAppearance];
        [self gemini_enableSpringTapFeedback];
    }
    return self;
}

- (void)setSymbolName:(NSString *)symbolName pointSize:(CGFloat)pointSize {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:pointSize weight:UIImageSymbolWeightMedium];
    UIImage *img = [UIImage systemImageNamed:symbolName withConfiguration:cfg];
    [self setImage:img forState:UIControlStateNormal];
}

- (void)setShowStatusDot:(BOOL)showStatusDot {
    _showStatusDot = showStatusDot;
    self.statusDotView.hidden = !showStatusDot;
}

- (void)setStatusDotColor:(UIColor *)statusDotColor {
    _statusDotColor = statusDotColor;
    self.statusDotView.backgroundColor = statusDotColor ?: [GeminiTheme accentEmerald];
}

- (void)refreshAppearance {
    self.backgroundColor = [GeminiTheme cardSurfaceColor];
    self.tintColor = [GeminiTheme textPrimaryColor];
    self.layer.borderColor = [GeminiTheme borderHighlightColor].CGColor;
    self.statusDotView.layer.borderColor = [GeminiTheme cardSurfaceColor].CGColor;
    BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
    self.layer.shadowOpacity = isDark ? 0.35 : 0.10;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self refreshAppearance];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat r = MIN(self.bounds.size.width, self.bounds.size.height) * 0.5;
    if (r > 0) {
        self.layer.cornerRadius = r;
        self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:r].CGPath;
    }
}

@end

#pragma mark - UIButton (GeminiTactile)

@implementation UIButton (GeminiTactile)

- (void)gemini_enableSpringTapFeedback {
    [self addTarget:self action:@selector(gemini_touchDown) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(gemini_touchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
}

- (void)gemini_touchDown {
    [UIView animateWithDuration:0.14
                          delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.transform = CGAffineTransformMakeScale(0.955, 0.955);
    } completion:nil];
}

- (void)gemini_touchUp {
    [UIView animateWithDuration:0.32
                          delay:0.0
         usingSpringWithDamping:0.65
          initialSpringVelocity:0.45
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

@end
