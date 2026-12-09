#import "JoystickOverlayView.h"
#import "GeminiUIKit.h"
#import "SimStorageManager.h"
#import <math.h>

@interface JoystickOverlayView ()
@property (nonatomic, strong) UIView *stickBaseView;
@property (nonatomic, strong) UIView *stickKnobView;
@property (nonatomic, strong) UILabel *speedInfoLabel;
@property (nonatomic, strong) GeminiSegmentedPill *speedTierPill;
@property (nonatomic, strong) UIButton *stepToggleBtn;
@property (nonatomic, assign) CGPoint stickVector; // normalized (-1..1, -1..1) where +y = North
@property (nonatomic, strong, nullable) NSTimer *moveTimer;
@end

@implementation JoystickOverlayView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        SimStorageManager *store = [SimStorageManager sharedManager];
        _speedTierIndex = store.joystickSpeedMode;
        _nudgeStepMeters = (store.joystickStepMeters >= 5.0) ? store.joystickStepMeters : 10.0;
        [self buildUI];
    }
    return self;
}

- (void)dealloc {
    [self stopJoystickTimer];
}

- (double)currentCruiseSpeedMPS {
    switch (self.speedTierIndex) {
        case 0: return 1.4;
        case 1: return 2.8;
        case 2: return 5.5;
        case 3: return 12.0;
        default: return 1.4;
    }
}

- (NSString *)currentSpeedTitle {
    switch (self.speedTierIndex) {
        case 0: return @"步行 1.4 m/s";
        case 1: return @"慢跑 2.8 m/s";
        case 2: return @"骑行 5.5 m/s";
        case 3: return @"驾车 12 m/s";
        default: return @"步行 1.4 m/s";
    }
}

- (void)buildUI {
    self.speedTierPill = [[GeminiSegmentedPill alloc] initWithTitles:@[@"步行", @"慢跑", @"骑行", @"驾车"] symbolNames:nil];
    self.speedTierPill.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedTierPill.selectedSegmentIndex = self.speedTierIndex;
    [self.speedTierPill addTarget:self action:@selector(speedTierChanged) forControlEvents:UIControlEventValueChanged];
    [self addSubview:self.speedTierPill];

    // 左侧圆形摇杆盘
    self.stickBaseView = [[UIView alloc] init];
    self.stickBaseView.translatesAutoresizingMaskIntoConstraints = NO;
    self.stickBaseView.backgroundColor = [GeminiTheme innerSurfaceColor];
    self.stickBaseView.layer.cornerRadius = 52.0;
    self.stickBaseView.layer.borderWidth = 1.0;
    self.stickBaseView.layer.borderColor = [GeminiTheme borderHighlightColor].CGColor;
    [self addSubview:self.stickBaseView];

    UILabel *nLbl = [[UILabel alloc] init];
    nLbl.translatesAutoresizingMaskIntoConstraints = NO;
    nLbl.text = @"N";
    nLbl.font = [UIFont systemFontOfSize:10.0 weight:UIFontWeightBold];
    nLbl.textColor = [GeminiTheme textSecondaryColor];
    [self.stickBaseView addSubview:nLbl];

    self.stickKnobView = [[UIView alloc] init];
    self.stickKnobView.translatesAutoresizingMaskIntoConstraints = NO;
    self.stickKnobView.backgroundColor = [GeminiTheme accentIndigo];
    self.stickKnobView.layer.cornerRadius = 21.0;
    self.stickKnobView.layer.shadowColor = [GeminiTheme accentIndigo].CGColor;
    self.stickKnobView.layer.shadowOpacity = 0.35;
    self.stickKnobView.layer.shadowRadius = 8.0;
    self.stickKnobView.layer.shadowOffset = CGSizeMake(0, 3);
    [self.stickBaseView addSubview:self.stickKnobView];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleStickPan:)];
    [self.stickBaseView addGestureRecognizer:pan];

    // 右侧四向微调圆钮 + 步长切换
    UIView *nudgeBox = [[UIView alloc] init];
    nudgeBox.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:nudgeBox];

    GeminiCircleIconButton *upBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"arrow.up" pointSize:13.0];
    GeminiCircleIconButton *downBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"arrow.down" pointSize:13.0];
    GeminiCircleIconButton *leftBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"arrow.left" pointSize:13.0];
    GeminiCircleIconButton *rightBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"arrow.right" pointSize:13.0];
    upBtn.tag = 1; downBtn.tag = 2; leftBtn.tag = 3; rightBtn.tag = 4;
    for (UIButton *b in @[upBtn, downBtn, leftBtn, rightBtn]) {
        [b addTarget:self action:@selector(nudgeDirectionTapped:) forControlEvents:UIControlEventTouchUpInside];
        [nudgeBox addSubview:b];
    }

    self.stepToggleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.stepToggleBtn.translatesAutoresizingMaskIntoConstraints = NO;
    self.stepToggleBtn.backgroundColor = [GeminiTheme chipInactiveBackground];
    self.stepToggleBtn.layer.cornerRadius = 15.0;
    self.stepToggleBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [self.stepToggleBtn setTitleColor:[GeminiTheme accentIndigo] forState:UIControlStateNormal];
    self.stepToggleBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    [self.stepToggleBtn addTarget:self action:@selector(toggleStepSizeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.stepToggleBtn gemini_enableSpringTapFeedback];
    [nudgeBox addSubview:self.stepToggleBtn];

    self.speedInfoLabel = [[UILabel alloc] init];
    self.speedInfoLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.speedInfoLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    self.speedInfoLabel.textColor = [GeminiTheme textSecondaryColor];
    self.speedInfoLabel.text = [NSString stringWithFormat:@"拖动摇杆连续行走 · %@", [self currentSpeedTitle]];
    [self addSubview:self.speedInfoLabel];

    [self refreshStepTitle];

    [NSLayoutConstraint activateConstraints:@[
        [self.speedTierPill.topAnchor constraintEqualToAnchor:self.topAnchor],
        [self.speedTierPill.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [self.speedTierPill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [self.speedTierPill.heightAnchor constraintEqualToConstant:34.0],

        [self.stickBaseView.topAnchor constraintEqualToAnchor:self.speedTierPill.bottomAnchor constant:10.0],
        [self.stickBaseView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10.0],
        [self.stickBaseView.widthAnchor constraintEqualToConstant:104.0],
        [self.stickBaseView.heightAnchor constraintEqualToConstant:104.0],

        [nLbl.topAnchor constraintEqualToAnchor:self.stickBaseView.topAnchor constant:5.0],
        [nLbl.centerXAnchor constraintEqualToAnchor:self.stickBaseView.centerXAnchor],

        [self.stickKnobView.centerXAnchor constraintEqualToAnchor:self.stickBaseView.centerXAnchor],
        [self.stickKnobView.centerYAnchor constraintEqualToAnchor:self.stickBaseView.centerYAnchor],
        [self.stickKnobView.widthAnchor constraintEqualToConstant:42.0],
        [self.stickKnobView.heightAnchor constraintEqualToConstant:42.0],

        [nudgeBox.centerYAnchor constraintEqualToAnchor:self.stickBaseView.centerYAnchor],
        [nudgeBox.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-8.0],
        [nudgeBox.widthAnchor constraintEqualToConstant:124.0],
        [nudgeBox.heightAnchor constraintEqualToConstant:112.0],

        [upBtn.topAnchor constraintEqualToAnchor:nudgeBox.topAnchor],
        [upBtn.centerXAnchor constraintEqualToAnchor:nudgeBox.centerXAnchor],
        [upBtn.widthAnchor constraintEqualToConstant:34.0],
        [upBtn.heightAnchor constraintEqualToConstant:34.0],

        [downBtn.bottomAnchor constraintEqualToAnchor:nudgeBox.bottomAnchor],
        [downBtn.centerXAnchor constraintEqualToAnchor:nudgeBox.centerXAnchor],
        [downBtn.widthAnchor constraintEqualToConstant:34.0],
        [downBtn.heightAnchor constraintEqualToConstant:34.0],

        [leftBtn.leadingAnchor constraintEqualToAnchor:nudgeBox.leadingAnchor],
        [leftBtn.centerYAnchor constraintEqualToAnchor:nudgeBox.centerYAnchor],
        [leftBtn.widthAnchor constraintEqualToConstant:34.0],
        [leftBtn.heightAnchor constraintEqualToConstant:34.0],

        [rightBtn.trailingAnchor constraintEqualToAnchor:nudgeBox.trailingAnchor],
        [rightBtn.centerYAnchor constraintEqualToAnchor:nudgeBox.centerYAnchor],
        [rightBtn.widthAnchor constraintEqualToConstant:34.0],
        [rightBtn.heightAnchor constraintEqualToConstant:34.0],

        [self.stepToggleBtn.centerXAnchor constraintEqualToAnchor:nudgeBox.centerXAnchor],
        [self.stepToggleBtn.centerYAnchor constraintEqualToAnchor:nudgeBox.centerYAnchor],
        [self.stepToggleBtn.widthAnchor constraintEqualToConstant:44.0],
        [self.stepToggleBtn.heightAnchor constraintEqualToConstant:30.0],

        [self.speedInfoLabel.topAnchor constraintEqualToAnchor:self.stickBaseView.bottomAnchor constant:8.0],
        [self.speedInfoLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:4.0],
        [self.speedInfoLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-4.0],
        [self.speedInfoLabel.bottomAnchor constraintEqualToAnchor:self.bottomAnchor]
    ]];
}

- (void)refreshStepTitle {
    [self.stepToggleBtn setTitle:[NSString stringWithFormat:@"%dm", (int)llround(self.nudgeStepMeters)] forState:UIControlStateNormal];
}

- (void)speedTierChanged {
    self.speedTierIndex = self.speedTierPill.selectedSegmentIndex;
    [SimStorageManager sharedManager].joystickSpeedMode = self.speedTierIndex;
    self.speedInfoLabel.text = [NSString stringWithFormat:@"拖动摇杆连续行走 · %@", [self currentSpeedTitle]];
}

- (void)toggleStepSizeTapped {
    if (self.nudgeStepMeters < 8.0) {
        self.nudgeStepMeters = 10.0;
    } else if (self.nudgeStepMeters < 18.0) {
        self.nudgeStepMeters = 20.0;
    } else if (self.nudgeStepMeters < 45.0) {
        self.nudgeStepMeters = 50.0;
    } else {
        self.nudgeStepMeters = 5.0;
    }
    [SimStorageManager sharedManager].joystickStepMeters = self.nudgeStepMeters;
    [self refreshStepTitle];
}

- (void)nudgeDirectionTapped:(UIButton *)sender {
    double e = 0.0, n = 0.0, course = 0.0;
    double step = self.nudgeStepMeters;
    switch (sender.tag) {
        case 1: n = step; course = 0.0; break;    // North
        case 2: n = -step; course = 180.0; break; // South
        case 3: e = -step; course = 270.0; break; // West
        case 4: e = step; course = 90.0; break;   // East
        default: break;
    }
    if ([self.delegate respondsToSelector:@selector(joystickDidMoveWithEastMeters:northMeters:speedMPS:courseDegrees:)]) {
        [self.delegate joystickDidMoveWithEastMeters:e northMeters:n speedMPS:[self currentCruiseSpeedMPS] courseDegrees:course];
    }
}

- (void)handleStickPan:(UIPanGestureRecognizer *)pan {
    CGFloat maxRadius = 31.0;
    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) {
        CGPoint p = [pan locationInView:self.stickBaseView];
        CGPoint center = CGPointMake(self.stickBaseView.bounds.size.width * 0.5, self.stickBaseView.bounds.size.height * 0.5);
        CGFloat dx = p.x - center.x;
        CGFloat dy = p.y - center.y;
        CGFloat dist = hypot(dx, dy);
        if (dist > maxRadius && dist > 0.001) {
            dx = dx * (maxRadius / dist);
            dy = dy * (maxRadius / dist);
        }
        self.stickKnobView.transform = CGAffineTransformMakeTranslation(dx, dy);
        // Screen Y down is South, so North is -dy
        self.stickVector = CGPointMake(dx / maxRadius, -dy / maxRadius);
        if (!self.moveTimer) {
            self.moveTimer = [NSTimer scheduledTimerWithTimeInterval:0.5
                                                              target:self
                                                            selector:@selector(tickJoystickMove)
                                                            userInfo:nil
                                                             repeats:YES];
        }
    } else {
        self.stickVector = CGPointZero;
        [self stopJoystickTimer];
        [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.65 initialSpringVelocity:0.4 options:0 animations:^{
            self.stickKnobView.transform = CGAffineTransformIdentity;
        } completion:nil];
    }
}

- (void)tickJoystickMove {
    double mag = hypot(self.stickVector.x, self.stickVector.y);
    if (mag < 0.08) return;
    double speed = [self currentCruiseSpeedMPS] * fmin(1.0, mag);
    double dt = 0.5;
    double eastM = (self.stickVector.x / mag) * speed * dt;
    double northM = (self.stickVector.y / mag) * speed * dt;
    double course = fmod((atan2(eastM, northM) * 180.0 / M_PI) + 360.0, 360.0);
    if ([self.delegate respondsToSelector:@selector(joystickDidMoveWithEastMeters:northMeters:speedMPS:courseDegrees:)]) {
        [self.delegate joystickDidMoveWithEastMeters:eastM northMeters:northM speedMPS:speed courseDegrees:course];
    }
}

- (void)stopJoystickTimer {
    if (self.moveTimer) {
        [self.moveTimer invalidate];
        self.moveTimer = nil;
    }
}

@end
