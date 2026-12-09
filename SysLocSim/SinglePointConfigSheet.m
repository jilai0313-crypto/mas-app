#import "SinglePointConfigSheet.h"
#import "GeminiUIKit.h"
#import "SimStorageManager.h"

@interface SinglePointConfigSheetViewController ()
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *sheetCard;
@property (nonatomic, strong) UISlider *altSlider;
@property (nonatomic, strong) UILabel *altValLabel;
@property (nonatomic, strong) UISlider *accSlider;
@property (nonatomic, strong) UILabel *accValLabel;
@property (nonatomic, strong) GeminiSegmentedPill *jitterPill;
@property (nonatomic, strong) UISwitch *autoDarkSwitch;
@end

@implementation SinglePointConfigSheetViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];

    SimStorageManager *store = [SimStorageManager sharedManager];

    self.backdropView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.backdropView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backdropView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    self.backdropView.alpha = 0.0;
    [self.view addSubview:self.backdropView];

    UITapGestureRecognizer *bgTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(closeTapped)];
    [self.backdropView addGestureRecognizer:bgTap];

    self.sheetCard = [[UIView alloc] init];
    self.sheetCard.translatesAutoresizingMaskIntoConstraints = NO;
    self.sheetCard.backgroundColor = [GeminiTheme sheetCanvasColor];
    self.sheetCard.layer.cornerRadius = 26.0;
    self.sheetCard.layer.cornerCurve = kCACornerCurveContinuous;
    self.sheetCard.clipsToBounds = YES;
    [self.view addSubview:self.sheetCard];

    UIView *handle = [[UIView alloc] init];
    handle.translatesAutoresizingMaskIntoConstraints = NO;
    handle.backgroundColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.28];
    handle.layer.cornerRadius = 2.5;
    [self.sheetCard addSubview:handle];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"单点高级参数与预设";
    titleLbl.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    [self.sheetCard addSubview:titleLbl];

    GeminiCircleIconButton *closeBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"xmark" pointSize:13.0];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.sheetCard addSubview:closeBtn];

    UILabel *presetTitle = [[UILabel alloc] init];
    presetTitle.translatesAutoresizingMaskIntoConstraints = NO;
    presetTitle.text = @"一键场景预设";
    presetTitle.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    presetTitle.textColor = [GeminiTheme textSecondaryColor];
    [self.sheetCard addSubview:presetTitle];

    UIStackView *presetRow = [[UIStackView alloc] init];
    presetRow.translatesAutoresizingMaskIntoConstraints = NO;
    presetRow.axis = UILayoutConstraintAxisHorizontal;
    presetRow.spacing = 8.0;
    presetRow.distribution = UIStackViewDistributionFillEqually;
    [self.sheetCard addSubview:presetRow];

    NSArray *presetNames = @[@"公司打卡", @"户外漫步", @"高楼层", @"绝对静止"];
    for (NSInteger i = 0; i < presetNames.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        b.backgroundColor = [GeminiTheme cardSurfaceColor];
        b.layer.cornerRadius = 14.0;
        b.layer.cornerCurve = kCACornerCurveContinuous;
        [b setTitle:presetNames[i] forState:UIControlStateNormal];
        [b setTitleColor:[GeminiTheme accentIndigo] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
        [b addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
        [b gemini_enableSpringTapFeedback];
        [presetRow addArrangedSubview:b];
    }

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [GeminiTheme cardSurfaceColor];
    card.layer.cornerRadius = 20.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    [self.sheetCard addSubview:card];

    UILabel *jitterTitle = [[UILabel alloc] init];
    jitterTitle.translatesAutoresizingMaskIntoConstraints = NO;
    jitterTitle.text = @"坐标保鲜与漂移模式";
    jitterTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    jitterTitle.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:jitterTitle];

    self.jitterPill = [[GeminiSegmentedPill alloc] initWithTitles:@[@"绝对静止", @"±0.5m 微漂", @"3-8m 漫步"] symbolNames:nil];
    self.jitterPill.translatesAutoresizingMaskIntoConstraints = NO;
    self.jitterPill.selectedSegmentIndex = store.singlePointJitterMode;
    [card addSubview:self.jitterPill];

    UILabel *altTitle = [[UILabel alloc] init];
    altTitle.translatesAutoresizingMaskIntoConstraints = NO;
    altTitle.text = @"模拟海拔高度";
    altTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    altTitle.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:altTitle];

    self.altValLabel = [[UILabel alloc] init];
    self.altValLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.altValLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightBold];
    self.altValLabel.textColor = [GeminiTheme accentIndigo];
    [card addSubview:self.altValLabel];

    self.altSlider = [[UISlider alloc] init];
    self.altSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.altSlider.minimumValue = -20.0f;
    self.altSlider.maximumValue = 800.0f;
    self.altSlider.value = (float)store.singlePointAltitude;
    self.altSlider.minimumTrackTintColor = [GeminiTheme accentIndigo];
    [self.altSlider addTarget:self action:@selector(slidersChanged) forControlEvents:UIControlEventValueChanged];
    [card addSubview:self.altSlider];

    UILabel *accTitle = [[UILabel alloc] init];
    accTitle.translatesAutoresizingMaskIntoConstraints = NO;
    accTitle.text = @"水平定位精度 (越小越精准)";
    accTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    accTitle.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:accTitle];

    self.accValLabel = [[UILabel alloc] init];
    self.accValLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.accValLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightBold];
    self.accValLabel.textColor = [GeminiTheme accentIndigo];
    [card addSubview:self.accValLabel];

    self.accSlider = [[UISlider alloc] init];
    self.accSlider.translatesAutoresizingMaskIntoConstraints = NO;
    self.accSlider.minimumValue = 3.0f;
    self.accSlider.maximumValue = 35.0f;
    self.accSlider.value = (float)store.singlePointAccuracy;
    self.accSlider.minimumTrackTintColor = [GeminiTheme accentIndigo];
    [self.accSlider addTarget:self action:@selector(slidersChanged) forControlEvents:UIControlEventValueChanged];
    [card addSubview:self.accSlider];

    UILabel *darkTitle = [[UILabel alloc] init];
    darkTitle.translatesAutoresizingMaskIntoConstraints = NO;
    darkTitle.text = @"底图随系统深浅色自动切换";
    darkTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    darkTitle.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:darkTitle];

    self.autoDarkSwitch = [[UISwitch alloc] init];
    self.autoDarkSwitch.translatesAutoresizingMaskIntoConstraints = NO;
    self.autoDarkSwitch.on = store.autoDarkMapEnabled;
    self.autoDarkSwitch.onTintColor = [GeminiTheme accentIndigo];
    [card addSubview:self.autoDarkSwitch];

    UIButton *saveBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    saveBtn.translatesAutoresizingMaskIntoConstraints = NO;
    saveBtn.backgroundColor = [GeminiTheme accentIndigo];
    saveBtn.layer.cornerRadius = 22.0;
    saveBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [saveBtn setTitle:@"保存并应用" forState:UIControlStateNormal];
    [saveBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    saveBtn.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightBold];
    [saveBtn addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [saveBtn gemini_enableSpringTapFeedback];
    [self.sheetCard addSubview:saveBtn];

    [self slidersChanged];

    [NSLayoutConstraint activateConstraints:@[
        [self.sheetCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10.0],
        [self.sheetCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10.0],
        [self.sheetCard.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10.0],

        [handle.topAnchor constraintEqualToAnchor:self.sheetCard.topAnchor constant:10.0],
        [handle.centerXAnchor constraintEqualToAnchor:self.sheetCard.centerXAnchor],
        [handle.widthAnchor constraintEqualToConstant:40.0],
        [handle.heightAnchor constraintEqualToConstant:5.0],

        [titleLbl.topAnchor constraintEqualToAnchor:handle.bottomAnchor constant:12.0],
        [titleLbl.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:18.0],

        [closeBtn.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-16.0],
        [closeBtn.widthAnchor constraintEqualToConstant:34.0],
        [closeBtn.heightAnchor constraintEqualToConstant:34.0],

        [presetTitle.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:12.0],
        [presetTitle.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:18.0],

        [presetRow.topAnchor constraintEqualToAnchor:presetTitle.bottomAnchor constant:7.0],
        [presetRow.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:14.0],
        [presetRow.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-14.0],
        [presetRow.heightAnchor constraintEqualToConstant:36.0],

        [card.topAnchor constraintEqualToAnchor:presetRow.bottomAnchor constant:12.0],
        [card.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:14.0],
        [card.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-14.0],

        [jitterTitle.topAnchor constraintEqualToAnchor:card.topAnchor constant:14.0],
        [jitterTitle.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],

        [self.jitterPill.topAnchor constraintEqualToAnchor:jitterTitle.bottomAnchor constant:8.0],
        [self.jitterPill.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
        [self.jitterPill.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
        [self.jitterPill.heightAnchor constraintEqualToConstant:34.0],

        [altTitle.topAnchor constraintEqualToAnchor:self.jitterPill.bottomAnchor constant:14.0],
        [altTitle.leadingAnchor constraintEqualToAnchor:jitterTitle.leadingAnchor],

        [self.altValLabel.centerYAnchor constraintEqualToAnchor:altTitle.centerYAnchor],
        [self.altValLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],

        [self.altSlider.topAnchor constraintEqualToAnchor:altTitle.bottomAnchor constant:4.0],
        [self.altSlider.leadingAnchor constraintEqualToAnchor:jitterTitle.leadingAnchor],
        [self.altSlider.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],

        [accTitle.topAnchor constraintEqualToAnchor:self.altSlider.bottomAnchor constant:12.0],
        [accTitle.leadingAnchor constraintEqualToAnchor:jitterTitle.leadingAnchor],

        [self.accValLabel.centerYAnchor constraintEqualToAnchor:accTitle.centerYAnchor],
        [self.accValLabel.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],

        [self.accSlider.topAnchor constraintEqualToAnchor:accTitle.bottomAnchor constant:4.0],
        [self.accSlider.leadingAnchor constraintEqualToAnchor:jitterTitle.leadingAnchor],
        [self.accSlider.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],

        [darkTitle.topAnchor constraintEqualToAnchor:self.accSlider.bottomAnchor constant:14.0],
        [darkTitle.leadingAnchor constraintEqualToAnchor:jitterTitle.leadingAnchor],
        [darkTitle.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16.0],

        [self.autoDarkSwitch.centerYAnchor constraintEqualToAnchor:darkTitle.centerYAnchor],
        [self.autoDarkSwitch.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],

        [saveBtn.topAnchor constraintEqualToAnchor:card.bottomAnchor constant:14.0],
        [saveBtn.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:14.0],
        [saveBtn.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-14.0],
        [saveBtn.heightAnchor constraintEqualToConstant:44.0],
        [saveBtn.bottomAnchor constraintEqualToAnchor:self.sheetCard.bottomAnchor constant:-16.0]
    ]];

    self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 60.0);
    self.sheetCard.alpha = 0.0;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.26 delay:0 usingSpringWithDamping:0.86 initialSpringVelocity:0.4 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.backdropView.alpha = 1.0;
        self.sheetCard.alpha = 1.0;
        self.sheetCard.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)dismissWithCompletion:(void (^ _Nullable)(void))completion {
    [UIView animateWithDuration:0.18 animations:^{
        self.backdropView.alpha = 0.0;
        self.sheetCard.alpha = 0.0;
        self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 40.0);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

- (void)slidersChanged {
    self.altValLabel.text = [NSString stringWithFormat:@"%.0f m", self.altSlider.value];
    self.accValLabel.text = [NSString stringWithFormat:@"±%.1f m", self.accSlider.value];
}

- (void)presetTapped:(UIButton *)sender {
    switch (sender.tag) {
        case 0:
            [self.jitterPill setSelectedSegmentIndex:LocationJitterModeMicroDrift animated:YES];
            self.altSlider.value = 18.0f;
            self.accSlider.value = 5.0f;
            break;
        case 1:
            [self.jitterPill setSelectedSegmentIndex:LocationJitterModeWalkingWander animated:YES];
            self.altSlider.value = 12.0f;
            self.accSlider.value = 6.5f;
            break;
        case 2:
            [self.jitterPill setSelectedSegmentIndex:LocationJitterModeMicroDrift animated:YES];
            self.altSlider.value = 120.0f;
            self.accSlider.value = 9.0f;
            break;
        case 3:
            [self.jitterPill setSelectedSegmentIndex:LocationJitterModeStationary animated:YES];
            self.altSlider.value = 15.0f;
            self.accSlider.value = 4.0f;
            break;
        default:
            break;
    }
    [self slidersChanged];
}

- (void)closeTapped {
    [self dismissWithCompletion:nil];
}

- (void)saveTapped {
    double alt = self.altSlider.value;
    double acc = self.accSlider.value;
    LocationJitterMode jitter = (LocationJitterMode)self.jitterPill.selectedSegmentIndex;
    BOOL autoDark = self.autoDarkSwitch.isOn;

    SimStorageManager *store = [SimStorageManager sharedManager];
    store.singlePointAltitude = alt;
    store.singlePointAccuracy = acc;
    store.singlePointJitterMode = jitter;
    store.autoDarkMapEnabled = autoDark;

    void (^cb)(double, double, LocationJitterMode, BOOL) = self.onSettingsChanged;
    [self dismissWithCompletion:^{
        if (cb) cb(alt, acc, jitter, autoDark);
    }];
}

@end
