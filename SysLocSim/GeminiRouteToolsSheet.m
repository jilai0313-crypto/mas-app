#import "GeminiRouteToolsSheet.h"
#import "GeminiUIKit.h"

#pragma mark - GeminiRouteToolsSheetViewController

@interface GeminiRouteToolsSheetViewController ()
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) GeminiGlassView *sheetCard;
@end

@implementation GeminiRouteToolsSheetViewController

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

    self.dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.36];
    self.dimView.alpha = 0.0;
    [self.view addSubview:self.dimView];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissSheet)];
    [self.dimView addGestureRecognizer:tap];

    self.sheetCard = [[GeminiGlassView alloc] initWithCornerRadius:28.0 elevated:YES];
    [self.view addSubview:self.sheetCard];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 12.0;
    [self.sheetCard.contentView addSubview:root];

    // 顶部拖拽条
    UIView *grabberWrap = [[UIView alloc] init];
    [grabberWrap.heightAnchor constraintEqualToConstant:5.0].active = YES;
    UIView *grabber = [[UIView alloc] init];
    grabber.translatesAutoresizingMaskIntoConstraints = NO;
    grabber.backgroundColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.35];
    grabber.layer.cornerRadius = 2.0;
    [grabberWrap addSubview:grabber];
    [NSLayoutConstraint activateConstraints:@[
        [grabber.centerXAnchor constraintEqualToAnchor:grabberWrap.centerXAnchor],
        [grabber.centerYAnchor constraintEqualToAnchor:grabberWrap.centerYAnchor],
        [grabber.widthAnchor constraintEqualToConstant:36.0],
        [grabber.heightAnchor constraintEqualToConstant:4.0]
    ]];
    [root addArrangedSubview:grabberWrap];

    // 标题行
    UIStackView *headerRow = [[UIStackView alloc] init];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.alignment = UIStackViewAlignmentCenter;
    headerRow.spacing = 8.0;

    UIImageSymbolConfiguration *titleSymCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *sparkle = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles" withConfiguration:titleSymCfg]];
    sparkle.tintColor = [GeminiTheme accentIndigo];
    [sparkle.widthAnchor constraintEqualToConstant:20.0].active = YES;
    [sparkle.heightAnchor constraintEqualToConstant:20.0].active = YES;

    UIStackView *titleStack = [[UIStackView alloc] init];
    titleStack.axis = UILayoutConstraintAxisVertical;
    titleStack.spacing = 1.5;
    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = @"路线与操场工具";
    titleLbl.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    UILabel *subLbl = [[UILabel alloc] init];
    subLbl.text = @"每组双选精简布局 · 支持按内容智能生成路线";
    subLbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    subLbl.textColor = [GeminiTheme textSecondaryColor];
    [titleStack addArrangedSubview:titleLbl];
    [titleStack addArrangedSubview:subLbl];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *closeCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:closeCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [GeminiTheme textSecondaryColor];
    closeBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    closeBtn.layer.cornerRadius = 15.0;
    [closeBtn.widthAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
    [closeBtn gemini_enableSpringTapFeedback];

    [headerRow addArrangedSubview:sparkle];
    [headerRow addArrangedSubview:titleStack];
    [headerRow addArrangedSubview:closeBtn];
    [root addArrangedSubview:headerRow];

    // 第 1 组：智能生成（2 选）
    [root addArrangedSubview:[self buildSectionTitle:@"智能生成"]];
    UIButton *smartCard = [self buildTileWithTitle:@"智能生成路线"
                                          subtitle:@"按描述自动规划"
                                        symbolName:@"sparkles"
                                       accentColor:[GeminiTheme accentIndigo]
                                       highlighted:YES
                                           enabled:YES
                                            action:GeminiRouteToolActionSmartGenerate];
    UIButton *trackCard = [self buildTileWithTitle:@"400m 标准操场"
                                          subtitle:@"准心一键生成"
                                        symbolName:@"sportscourt.fill"
                                       accentColor:[GeminiTheme accentEmerald]
                                       highlighted:NO
                                           enabled:YES
                                            action:GeminiRouteToolActionTrack400m];
    [root addArrangedSubview:[self buildTwoColumnRow:smartCard right:trackCard]];

    // 第 2 组：轨迹与文件（2 选，合并原 3 个重复 GPX 入口）
    [root addArrangedSubview:[self buildSectionTitle:@"轨迹与文件"]];
    UIButton *importCard = [self buildTileWithTitle:@"导入 GPX"
                                           subtitle:@"本机 /tmp 或系统文件"
                                         symbolName:@"doc.badge.plus"
                                        accentColor:[GeminiTheme accentBlue]
                                        highlighted:NO
                                            enabled:YES
                                             action:GeminiRouteToolActionImportGPX];
    NSString *libSub = [NSString stringWithFormat:@"%lu 条已存轨迹", (unsigned long)self.savedRouteCount];
    UIButton *libCard = [self buildTileWithTitle:@"已保存轨迹库"
                                        subtitle:libSub
                                      symbolName:@"folder.fill"
                                     accentColor:[GeminiTheme accentViolet]
                                     highlighted:NO
                                         enabled:YES
                                          action:GeminiRouteToolActionSavedLibrary];
    [root addArrangedSubview:[self buildTwoColumnRow:importCard right:libCard]];

    // 第 3 组：起跑与绘制（2 选）
    [root addArrangedSubview:[self buildSectionTitle:@"起跑与绘制"]];
    UIButton *prelockCard = [self buildTileWithTitle:@"预定位起跑点"
                                            subtitle:(self.hasRoute ? @"锁定起跑防瞬移" : @"请先加载路线")
                                          symbolName:@"location.circle.fill"
                                         accentColor:[GeminiTheme accentCoral]
                                         highlighted:NO
                                             enabled:self.hasRoute
                                              action:GeminiRouteToolActionPrelockStart];
    UIButton *drawCard = [self buildTileWithTitle:(self.manualDrawEnabled ? @"手动画线 · 开启" : @"手动画线")
                                         subtitle:(self.manualDrawEnabled ? @"点此关闭防误触" : @"点击地图临时描点")
                                       symbolName:@"pencil.tip.crop.circle"
                                      accentColor:[GeminiTheme accentEmerald]
                                      highlighted:self.manualDrawEnabled
                                          enabled:YES
                                           action:GeminiRouteToolActionToggleManualDraw];
    [root addArrangedSubview:[self buildTwoColumnRow:prelockCard right:drawCard]];

    // 后台长跑防休眠开关条（不打断音乐与语音播报）
    UIButton *keepAliveBtn = [self buildFooterButton:(self.backgroundKeepAliveEnabled ? @"后台静音防休眠 · 已开启" : @"后台静音防休眠 · 已关闭（推荐50圈开启）")
                                              symbol:@"bolt.shield.fill"
                                               color:(self.backgroundKeepAliveEnabled ? [GeminiTheme accentEmerald] : [GeminiTheme textSecondaryColor])
                                              action:GeminiRouteToolActionToggleKeepAlive];
    [root addArrangedSubview:keepAliveBtn];

    // 底部辅助行（仅在有路线或手动画点时展示）
    if (self.hasRoute || (self.manualDrawEnabled && self.waypointCount > 0)) {
        UIStackView *footerRow = [[UIStackView alloc] init];
        footerRow.axis = UILayoutConstraintAxisHorizontal;
        footerRow.distribution = UIStackViewDistributionFillEqually;
        footerRow.spacing = 10.0;

        if (self.manualDrawEnabled && self.waypointCount > 0) {
            UIButton *undoBtn = [self buildFooterButton:@"撤销上一点"
                                                 symbol:@"arrow.uturn.backward"
                                                  color:[GeminiTheme accentBlue]
                                                 action:GeminiRouteToolActionUndoWaypoint];
            [footerRow addArrangedSubview:undoBtn];
        }
        if (self.hasRoute) {
            UIButton *exportBtn = [self buildFooterButton:@"导出 GPX"
                                                   symbol:@"square.and.arrow.up"
                                                    color:[GeminiTheme accentIndigo]
                                                   action:GeminiRouteToolActionExportGPX];
            [footerRow addArrangedSubview:exportBtn];
        }
        UIButton *clearBtn = [self buildFooterButton:@"清空路线"
                                              symbol:@"trash"
                                               color:[GeminiTheme accentRose]
                                              action:GeminiRouteToolActionClearRoute];
        [footerRow addArrangedSubview:clearBtn];
        [root addArrangedSubview:footerRow];
    }

    [NSLayoutConstraint activateConstraints:@[
        [self.sheetCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12.0],
        [self.sheetCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12.0],
        [self.sheetCard.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8.0],

        [root.topAnchor constraintEqualToAnchor:self.sheetCard.contentView.topAnchor constant:10.0],
        [root.leadingAnchor constraintEqualToAnchor:self.sheetCard.contentView.leadingAnchor constant:15.0],
        [root.trailingAnchor constraintEqualToAnchor:self.sheetCard.contentView.trailingAnchor constant:-15.0],
        [root.bottomAnchor constraintEqualToAnchor:self.sheetCard.contentView.bottomAnchor constant:-16.0]
    ]];

    self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 260.0);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.38
                          delay:0.0
         usingSpringWithDamping:0.84
          initialSpringVelocity:0.35
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.dimView.alpha = 1.0;
        self.sheetCard.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (UILabel *)buildSectionTitle:(NSString *)text {
    UILabel *lbl = [[UILabel alloc] init];
    lbl.text = text;
    lbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    lbl.textColor = [GeminiTheme textSecondaryColor];
    return lbl;
}

- (UIStackView *)buildTwoColumnRow:(UIView *)left right:(UIView *)right {
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[left, right]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 10.0;
    return row;
}

- (UIButton *)buildTileWithTitle:(NSString *)title
                        subtitle:(NSString *)subtitle
                      symbolName:(NSString *)symbolName
                     accentColor:(UIColor *)accent
                     highlighted:(BOOL)highlighted
                         enabled:(BOOL)enabled
                          action:(GeminiRouteToolAction)action {
    UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
    card.tag = action;
    card.enabled = enabled;
    card.alpha = enabled ? 1.0 : 0.45;
    card.backgroundColor = highlighted ? [accent colorWithAlphaComponent:0.14] : [GeminiTheme innerSurfaceColor];
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderWidth = highlighted ? 0.8 : 0.5;
    card.layer.borderColor = highlighted
        ? [accent colorWithAlphaComponent:0.32].CGColor
        : [GeminiTheme borderHighlightColor].CGColor;
    [card.heightAnchor constraintEqualToConstant:72.0].active = YES;
    [card addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
    [card gemini_enableSpringTapFeedback];

    UIView *iconBg = [[UIView alloc] init];
    iconBg.translatesAutoresizingMaskIntoConstraints = NO;
    iconBg.userInteractionEnabled = NO;
    iconBg.backgroundColor = [accent colorWithAlphaComponent:0.16];
    iconBg.layer.cornerRadius = 12.0;
    iconBg.layer.cornerCurve = kCACornerCurveContinuous;
    [card addSubview:iconBg];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14.5 weight:UIImageSymbolWeightSemibold];
    UIImageView *iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolName withConfiguration:cfg]];
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.tintColor = accent;
    iconView.contentMode = UIViewContentModeScaleAspectFit;
    [iconBg addSubview:iconView];

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    tLbl.userInteractionEnabled = NO;
    tLbl.text = title;
    tLbl.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    tLbl.textColor = [GeminiTheme textPrimaryColor];
    tLbl.adjustsFontSizeToFitWidth = YES;
    tLbl.minimumScaleFactor = 0.85;
    [card addSubview:tLbl];

    UILabel *sLbl = [[UILabel alloc] init];
    sLbl.translatesAutoresizingMaskIntoConstraints = NO;
    sLbl.userInteractionEnabled = NO;
    sLbl.text = subtitle;
    sLbl.font = [UIFont systemFontOfSize:10.8 weight:UIFontWeightRegular];
    sLbl.textColor = [GeminiTheme textSecondaryColor];
    sLbl.adjustsFontSizeToFitWidth = YES;
    sLbl.minimumScaleFactor = 0.82;
    [card addSubview:sLbl];

    [NSLayoutConstraint activateConstraints:@[
        [iconBg.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:11.0],
        [iconBg.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        [iconBg.widthAnchor constraintEqualToConstant:34.0],
        [iconBg.heightAnchor constraintEqualToConstant:34.0],

        [iconView.centerXAnchor constraintEqualToAnchor:iconBg.centerXAnchor],
        [iconView.centerYAnchor constraintEqualToAnchor:iconBg.centerYAnchor],

        [tLbl.leadingAnchor constraintEqualToAnchor:iconBg.trailingAnchor constant:9.0],
        [tLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-10.0],
        [tLbl.bottomAnchor constraintEqualToAnchor:card.centerYAnchor constant:-1.0],

        [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
        [sLbl.trailingAnchor constraintEqualToAnchor:tLbl.trailingAnchor],
        [sLbl.topAnchor constraintEqualToAnchor:card.centerYAnchor constant:2.0]
    ]];

    return card;
}

- (UIButton *)buildFooterButton:(NSString *)title symbol:(NSString *)symbol color:(UIColor *)color action:(GeminiRouteToolAction)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.tag = action;
    [btn setTitle:title forState:UIControlStateNormal];
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
    [btn setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [btn setTitleColor:color forState:UIControlStateNormal];
    btn.tintColor = color;
    btn.backgroundColor = [color colorWithAlphaComponent:0.12];
    btn.layer.cornerRadius = 14.0;
    btn.layer.cornerCurve = kCACornerCurveContinuous;
    btn.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
    [btn.heightAnchor constraintEqualToConstant:40.0].active = YES;
    [btn addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];
    return btn;
}

- (void)tileTapped:(UIButton *)sender {
    GeminiRouteToolAction act = (GeminiRouteToolAction)sender.tag;
    void (^cb)(GeminiRouteToolAction) = self.onSelectAction;
    [self dismissWithCompletion:^{
        if (cb) cb(act);
    }];
}

- (void)dismissSheet {
    [self dismissWithCompletion:nil];
}

- (void)dismissWithCompletion:(nullable void (^)(void))completion {
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 220.0);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

@end

#pragma mark - GeminiSmartRoutePromptViewController

@interface GeminiSmartRoutePromptViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) GeminiGlassView *cardView;
@property (nonatomic, strong) UITextField *promptField;
@property (nonatomic, strong) NSLayoutConstraint *cardCenterYConstraint;
@end

@implementation GeminiSmartRoutePromptViewController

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

    self.dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.40];
    self.dimView.alpha = 0.0;
    [self.view addSubview:self.dimView];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissModal)];
    [self.dimView addGestureRecognizer:tap];

    self.cardView = [[GeminiGlassView alloc] initWithCornerRadius:26.0 elevated:YES];
    [self.view addSubview:self.cardView];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 12.0;
    [self.cardView.contentView addSubview:root];

    // 标题
    UIStackView *header = [[UIStackView alloc] init];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;

    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:17.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles" withConfiguration:symCfg]];
    icon.tintColor = [GeminiTheme accentIndigo];
    [icon.widthAnchor constraintEqualToConstant:22.0].active = YES;

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = @"智能生成路线";
    titleLbl.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:cCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [GeminiTheme textSecondaryColor];
    closeBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    closeBtn.layer.cornerRadius = 15.0;
    [closeBtn.widthAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn addTarget:self action:@selector(dismissModal) forControlEvents:UIControlEventTouchUpInside];

    [header addArrangedSubview:icon];
    [header addArrangedSubview:titleLbl];
    [header addArrangedSubview:closeBtn];
    [root addArrangedSubview:header];

    UILabel *hintLbl = [[UILabel alloc] init];
    hintLbl.text = @"输入距离、时长、形状或目的地，自动以当前地图中心规划路线：";
    hintLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    hintLbl.textColor = [GeminiTheme textSecondaryColor];
    hintLbl.numberOfLines = 2;
    [root addArrangedSubview:hintLbl];

    // 输入框容器
    UIView *fieldBox = [[UIView alloc] init];
    fieldBox.backgroundColor = [GeminiTheme innerSurfaceColor];
    fieldBox.layer.cornerRadius = 15.0;
    fieldBox.layer.cornerCurve = kCACornerCurveContinuous;
    fieldBox.layer.borderWidth = 0.8;
    fieldBox.layer.borderColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.28].CGColor;
    [fieldBox.heightAnchor constraintEqualToConstant:46.0].active = YES;

    self.promptField = [[UITextField alloc] init];
    self.promptField.translatesAutoresizingMaskIntoConstraints = NO;
    self.promptField.placeholder = @"如：3公里 沿路环线 / 操场跑 5km / 去奥森";
    self.promptField.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
    self.promptField.textColor = [GeminiTheme textPrimaryColor];
    self.promptField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.promptField.returnKeyType = UIReturnKeyGo;
    self.promptField.delegate = self;
    [fieldBox addSubview:self.promptField];

    [NSLayoutConstraint activateConstraints:@[
        [self.promptField.topAnchor constraintEqualToAnchor:fieldBox.topAnchor],
        [self.promptField.bottomAnchor constraintEqualToAnchor:fieldBox.bottomAnchor],
        [self.promptField.leadingAnchor constraintEqualToAnchor:fieldBox.leadingAnchor constant:13.0],
        [self.promptField.trailingAnchor constraintEqualToAnchor:fieldBox.trailingAnchor constant:-10.0]
    ]];
    [root addArrangedSubview:fieldBox];

    // 2 列快捷提示胶囊
    NSArray<NSArray<NSString *> *> *presetRows = @[
        @[@"3公里 沿路环线", @"5公里 公园慢跑"],
        @[@"2公里 折返跑", @"操场跑 3公里"],
        @[@"3公里 爱心轨迹", @"20分钟 轻松跑"]
    ];
    for (NSArray<NSString *> *pair in presetRows) {
        UIStackView *row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 8.0;
        for (NSString *preset in pair) {
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
            [chip setTitle:preset forState:UIControlStateNormal];
            chip.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
            [chip setTitleColor:[GeminiTheme accentBlue] forState:UIControlStateNormal];
            chip.backgroundColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.11];
            chip.layer.cornerRadius = 12.0;
            chip.layer.cornerCurve = kCACornerCurveContinuous;
            [chip.heightAnchor constraintEqualToConstant:33.0].active = YES;
            [chip addTarget:self action:@selector(presetChipTapped:) forControlEvents:UIControlEventTouchUpInside];
            [chip gemini_enableSpringTapFeedback];
            [row addArrangedSubview:chip];
        }
        [root addArrangedSubview:row];
    }

    // 底部极光渐变生成按钮
    GeminiGradientButton *genBtn = [[GeminiGradientButton alloc] initWithFrame:CGRectZero];
    [genBtn setTitle:@"立即生成路线" forState:UIControlStateNormal];
    genBtn.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    genBtn.layer.cornerRadius = 16.0;
    [genBtn.heightAnchor constraintEqualToConstant:46.0].active = YES;
    [genBtn addTarget:self action:@selector(submitAction) forControlEvents:UIControlEventTouchUpInside];
    [root addArrangedSubview:genBtn];

    self.cardCenterYConstraint = [self.cardView.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-40.0];
    [NSLayoutConstraint activateConstraints:@[
        [self.cardView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
        [self.cardView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16.0],
        self.cardCenterYConstraint,

        [root.topAnchor constraintEqualToAnchor:self.cardView.contentView.topAnchor constant:16.0],
        [root.leadingAnchor constraintEqualToAnchor:self.cardView.contentView.leadingAnchor constant:16.0],
        [root.trailingAnchor constraintEqualToAnchor:self.cardView.contentView.trailingAnchor constant:-16.0],
        [root.bottomAnchor constraintEqualToAnchor:self.cardView.contentView.bottomAnchor constant:-16.0]
    ]];

    self.cardView.transform = CGAffineTransformMakeScale(0.92, 0.92);
    self.cardView.alpha = 0.0;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.32
                          delay:0.0
         usingSpringWithDamping:0.84
          initialSpringVelocity:0.40
                        options:UIViewAnimationOptionCurveEaseOut
                     animations:^{
        self.dimView.alpha = 1.0;
        self.cardView.alpha = 1.0;
        self.cardView.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        [self.promptField becomeFirstResponder];
    }];
}

- (void)presetChipTapped:(UIButton *)sender {
    NSString *text = sender.currentTitle;
    if (text.length > 0) {
        self.promptField.text = text;
        [self submitAction];
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self submitAction];
    return YES;
}

- (void)submitAction {
    NSString *text = [self.promptField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) {
        self.promptField.text = @"3公里 沿路环线";
        text = self.promptField.text;
    }
    [self.promptField resignFirstResponder];
    void (^cb)(NSString *) = self.onSubmitPrompt;
    [self dismissWithCompletion:^{
        if (cb) cb(text);
    }];
}

- (void)dismissModal {
    [self.promptField resignFirstResponder];
    [self dismissWithCompletion:nil];
}

- (void)dismissWithCompletion:(nullable void (^)(void))completion {
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

@end
