#import "SimDiagnosticsSheet.h"
#import "GeminiUIKit.h"
#import "LocationSimEngine.h"
#import "RouteSimEngine.h"
#import "BackgroundKeepAliveManager.h"
#import <objc/message.h>

@interface SimDiagnosticsSheetViewController ()
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *sheetCard;
@property (nonatomic, strong) UIView *summaryBanner;
@property (nonatomic, strong) UILabel *summaryTitleLabel;
@property (nonatomic, strong) UILabel *summarySubLabel;
@property (nonatomic, strong) UIStackView *cardsStack;
@property (nonatomic, strong) UIButton *stopBtn;
@end

@implementation SimDiagnosticsSheetViewController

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
    titleLbl.text = @"定位生效自检仪";
    titleLbl.font = [UIFont systemFontOfSize:18.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    [self.sheetCard addSubview:titleLbl];

    GeminiCircleIconButton *closeBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"xmark" pointSize:13.0];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.sheetCard addSubview:closeBtn];

    self.summaryBanner = [[UIView alloc] init];
    self.summaryBanner.translatesAutoresizingMaskIntoConstraints = NO;
    self.summaryBanner.layer.cornerRadius = 20.0;
    self.summaryBanner.layer.cornerCurve = kCACornerCurveContinuous;
    [self.sheetCard addSubview:self.summaryBanner];

    self.summaryTitleLabel = [[UILabel alloc] init];
    self.summaryTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.summaryTitleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightBold];
    self.summaryTitleLabel.textColor = [UIColor whiteColor];
    [self.summaryBanner addSubview:self.summaryTitleLabel];

    self.summarySubLabel = [[UILabel alloc] init];
    self.summarySubLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.summarySubLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.summarySubLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.88];
    self.summarySubLabel.numberOfLines = 2;
    [self.summaryBanner addSubview:self.summarySubLabel];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.sheetCard addSubview:scroll];

    self.cardsStack = [[UIStackView alloc] init];
    self.cardsStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardsStack.axis = UILayoutConstraintAxisVertical;
    self.cardsStack.spacing = 9.0;
    [scroll addSubview:self.cardsStack];

    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.translatesAutoresizingMaskIntoConstraints = NO;
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.spacing = 10.0;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    [self.sheetCard addSubview:btnRow];

    UIButton *refreshBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    refreshBtn.backgroundColor = [GeminiTheme chipInactiveBackground];
    refreshBtn.layer.cornerRadius = 21.0;
    refreshBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [refreshBtn setTitle:@"重新探测" forState:UIControlStateNormal];
    [refreshBtn setTitleColor:[GeminiTheme textPrimaryColor] forState:UIControlStateNormal];
    refreshBtn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
    [refreshBtn addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventTouchUpInside];
    [refreshBtn gemini_enableSpringTapFeedback];

    self.stopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.stopBtn.backgroundColor = [GeminiTheme accentIndigo];
    self.stopBtn.layer.cornerRadius = 21.0;
    self.stopBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [self.stopBtn setTitle:@"恢复真实定位" forState:UIControlStateNormal];
    [self.stopBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.stopBtn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightBold];
    [self.stopBtn addTarget:self action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.stopBtn gemini_enableSpringTapFeedback];

    [btnRow addArrangedSubview:refreshBtn];
    [btnRow addArrangedSubview:self.stopBtn];

    [NSLayoutConstraint activateConstraints:@[
        [self.sheetCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10.0],
        [self.sheetCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10.0],
        [self.sheetCard.topAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:48.0],
        [self.sheetCard.heightAnchor constraintEqualToConstant:520.0],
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

        [self.summaryBanner.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:12.0],
        [self.summaryBanner.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:14.0],
        [self.summaryBanner.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-14.0],

        [self.summaryTitleLabel.topAnchor constraintEqualToAnchor:self.summaryBanner.topAnchor constant:14.0],
        [self.summaryTitleLabel.leadingAnchor constraintEqualToAnchor:self.summaryBanner.leadingAnchor constant:16.0],
        [self.summaryTitleLabel.trailingAnchor constraintEqualToAnchor:self.summaryBanner.trailingAnchor constant:-16.0],

        [self.summarySubLabel.topAnchor constraintEqualToAnchor:self.summaryTitleLabel.bottomAnchor constant:4.0],
        [self.summarySubLabel.leadingAnchor constraintEqualToAnchor:self.summaryTitleLabel.leadingAnchor],
        [self.summarySubLabel.trailingAnchor constraintEqualToAnchor:self.summaryTitleLabel.trailingAnchor],
        [self.summarySubLabel.bottomAnchor constraintEqualToAnchor:self.summaryBanner.bottomAnchor constant:-14.0],

        [scroll.topAnchor constraintEqualToAnchor:self.summaryBanner.bottomAnchor constant:10.0],
        [scroll.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:btnRow.topAnchor constant:-10.0],

        [self.cardsStack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [self.cardsStack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:14.0],
        [self.cardsStack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-14.0],
        [self.cardsStack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [self.cardsStack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-28.0],

        [btnRow.leadingAnchor constraintEqualToAnchor:self.sheetCard.leadingAnchor constant:14.0],
        [btnRow.trailingAnchor constraintEqualToAnchor:self.sheetCard.trailingAnchor constant:-14.0],
        [btnRow.heightAnchor constraintEqualToConstant:42.0],
        [btnRow.bottomAnchor constraintEqualToAnchor:self.sheetCard.bottomAnchor constant:-14.0]
    ]];

    self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 60.0);
    self.sheetCard.alpha = 0.0;
    [self reloadDiagnostics];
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

- (void)refreshWithSystemLocation:(nullable CLLocation *)loc {
    self.latestSystemLocation = loc;
    if (self.isViewLoaded) {
        [self reloadDiagnostics];
    }
}

- (void)closeTapped {
    [self dismissWithCompletion:nil];
}

- (void)refreshTapped {
    if (self.onRequestRefreshLocation) {
        self.onRequestRefreshLocation();
    }
    [self reloadDiagnostics];
}

- (void)stopTapped {
    void (^cb)(void) = self.onRequestStopSimulation;
    [self dismissWithCompletion:^{
        if (cb) cb();
    }];
}

- (UIView *)buildDiagnosticCardWithTitle:(NSString *)title
                                  badge:(NSString *)badgeText
                             badgeColor:(UIColor *)badgeColor
                                 detail:(NSString *)detail {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [GeminiTheme cardSurfaceColor];
    card.layer.cornerRadius = 16.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    tLbl.text = title;
    tLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    tLbl.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:tLbl];

    UILabel *bLbl = [[UILabel alloc] init];
    bLbl.translatesAutoresizingMaskIntoConstraints = NO;
    bLbl.text = [NSString stringWithFormat:@"  %@  ", badgeText];
    bLbl.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
    bLbl.textColor = badgeColor;
    bLbl.backgroundColor = [badgeColor colorWithAlphaComponent:0.14];
    bLbl.layer.cornerRadius = 10.0;
    bLbl.layer.masksToBounds = YES;
    [card addSubview:bLbl];

    UILabel *dLbl = [[UILabel alloc] init];
    dLbl.translatesAutoresizingMaskIntoConstraints = NO;
    dLbl.text = detail;
    dLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
    dLbl.textColor = [GeminiTheme textSecondaryColor];
    dLbl.numberOfLines = 0;
    [card addSubview:dLbl];

    [NSLayoutConstraint activateConstraints:@[
        [tLbl.topAnchor constraintEqualToAnchor:card.topAnchor constant:11.0],
        [tLbl.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],

        [bLbl.centerYAnchor constraintEqualToAnchor:tLbl.centerYAnchor],
        [bLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12.0],
        [bLbl.heightAnchor constraintEqualToConstant:20.0],

        [dLbl.topAnchor constraintEqualToAnchor:tLbl.bottomAnchor constant:5.0],
        [dLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
        [dLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
        [dLbl.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-11.0]
    ]];
    return card;
}

- (void)reloadDiagnostics {
    for (UIView *v in [self.cardsStack.arrangedSubviews copy]) {
        [self.cardsStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }

    LocationSimEngine *sim = [LocationSimEngine sharedEngine];
    RouteSimEngine *route = [RouteSimEngine sharedEngine];
    BOOL clAvailable = [LocationSimEngine isCLSimulationAvailable];
    BOOL isSpoofing = sim.isSimulating || route.isRunning;

    CLAuthorizationStatus auth = [CLLocationManager authorizationStatus];
    BOOL authOK = (auth == kCLAuthorizationStatusAuthorizedAlways || auth == kCLAuthorizationStatusAuthorizedWhenInUse);
    BOOL preciseOK = YES;
    CLLocationManager *tmpMgr = [[CLLocationManager alloc] init];
    SEL accSel = NSSelectorFromString(@"accuracyAuthorization");
    if ([tmpMgr respondsToSelector:accSel]) {
        NSInteger accAuth = ((NSInteger (*)(id, SEL))objc_msgSend)(tmpMgr, accSel);
        preciseOK = (accAuth == 0);
    }

    CLLocationDistance echoDelta = -1.0;
    if (sim.isSimulating && CLLocationCoordinate2DIsValid(sim.activeWGS84Coordinate) && self.latestSystemLocation) {
        echoDelta = [LocationSimEngine distanceFromCoordinate:sim.activeWGS84Coordinate
                                                 toCoordinate:self.latestSystemLocation.coordinate];
    }

    if (!clAvailable) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentRose];
        self.summaryTitleLabel.text = @"系统定位引擎不可用";
        self.summarySubLabel.text = @"未加载 CLSimulationManager，请确认 entitlements 签名完整。";
    } else if (!isSpoofing) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentBlue];
        self.summaryTitleLabel.text = @"当前为系统真实 GPS 定位";
        self.summarySubLabel.text = @"未开启虚拟位置接管；锁点、摇杆或跑步后可在此实时核验。";
    } else if (echoDelta >= 0 && echoDelta < 25.0) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentEmerald];
        self.summaryTitleLabel.text = @"全系统虚拟定位已生效";
        self.summarySubLabel.text = [NSString stringWithFormat:@"locationd 回读误差 %.1f m，微信 / 地图 / 运动 App 同步有效。", echoDelta];
    } else if (echoDelta >= 25.0) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentCoral];
        self.summaryTitleLabel.text = @"回读坐标存在偏差";
        self.summarySubLabel.text = [NSString stringWithFormat:@"注入与回读相差 %.0f m，请点“重新探测”或重新锁定。", echoDelta];
    } else {
        self.summaryBanner.backgroundColor = [GeminiTheme accentIndigo];
        self.summaryTitleLabel.text = @"虚拟定位注入运行中";
        self.summarySubLabel.text = @"正在向 locationd 推送虚拟坐标，等待系统 GPS 回读。";
    }

    self.stopBtn.enabled = isSpoofing;
    self.stopBtn.alpha = isSpoofing ? 1.0 : 0.45;

    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"1. 系统定位守护进程 (locationd)"
                                                                     badge:(clAvailable ? @"正常" : @"异常")
                                                                badgeColor:(clAvailable ? [GeminiTheme accentEmerald] : [GeminiTheme accentRose])
                                                                    detail:(clAvailable ? @"CLSimulationManager 通道就绪，零注入直连系统定位服务。" : @"无法初始化 CLSimulationManager。")]];

    NSString *permBadge = (authOK && preciseOK) ? @"完整" : (authOK ? @"模糊定位" : @"未授权");
    UIColor *permColor = (authOK && preciseOK) ? [GeminiTheme accentEmerald] : [GeminiTheme accentCoral];
    NSString *permDetail = [NSString stringWithFormat:@"授权：%@ · 精确位置：%@",
                            (auth == kCLAuthorizationStatusAuthorizedAlways ? @"始终允许" : (auth == kCLAuthorizationStatusAuthorizedWhenInUse ? @"使用期间" : @"未开启")),
                            (preciseOK ? @"已开启" : @"未开启")];
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"2. 定位权限与精确位置"
                                                                     badge:permBadge
                                                                badgeColor:permColor
                                                                    detail:permDetail]];

    NSString *injText = (sim.isSimulating && CLLocationCoordinate2DIsValid(sim.activeWGS84Coordinate))
        ? [NSString stringWithFormat:@"注入：%.6f, %.6f（海拔 %.0fm / 精度 %.1fm）",
           sim.activeWGS84Coordinate.latitude, sim.activeWGS84Coordinate.longitude, sim.activeAltitude, sim.activeAccuracy]
        : @"注入：暂无活跃注入";
    NSString *echoText = @"回读：暂未收到 CLLocation 回调";
    if (self.latestSystemLocation) {
        NSTimeInterval age = fabs([[NSDate date] timeIntervalSinceDate:self.latestSystemLocation.timestamp]);
        echoText = [NSString stringWithFormat:@"回读：%.6f, %.6f（鲜活度 %.1fs 前 / 精度 %.1fm）",
                    self.latestSystemLocation.coordinate.latitude,
                    self.latestSystemLocation.coordinate.longitude,
                    age,
                    self.latestSystemLocation.horizontalAccuracy];
    }
    NSString *deltaBadge = (echoDelta < 0) ? @"待机" : (echoDelta < 25.0 ? [NSString stringWithFormat:@"±%.1fm", echoDelta] : [NSString stringWithFormat:@"偏%.0fm", echoDelta]);
    UIColor *deltaColor = (echoDelta < 0) ? [GeminiTheme textSecondaryColor] : (echoDelta < 25.0 ? [GeminiTheme accentEmerald] : [GeminiTheme accentCoral]);
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"3. 注入坐标 vs 系统回读"
                                                                     badge:deltaBadge
                                                                badgeColor:deltaColor
                                                                    detail:[NSString stringWithFormat:@"%@\n%@", injText, echoText]]];

    BOOL bgAlive = [BackgroundKeepAliveManager sharedManager].isPlaying;
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"4. 后台保活与高频脉冲"
                                                                     badge:(bgAlive ? @"0.6s 脉冲保活中" : @"未激活")
                                                                badgeColor:(bgAlive ? [GeminiTheme accentEmerald] : [GeminiTheme textSecondaryColor])
                                                                    detail:(bgAlive ? @"不可闻微抖音频 + 后台任务续期运行中，持续向微信/腾讯地图推送鲜活时间戳。" : @"开启单点锁定后将自动启用后台防断流保活。")]];

    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"5. 微信 / 腾讯地图生效提示"
                                                                     badge:@"必看"
                                                                badgeColor:[GeminiTheme accentBlue]
                                                                    detail:@"① 请确认系统「设置 → 隐私与安全性 → 定位服务 → 微信 / 腾讯地图」已开启「精确位置」；\n② 跨城锁点后若微信仍显示旧缓存，上滑杀掉微信后台重进（或开关一次 Wi-Fi 刷新 BSSID 缓存）即可秒切。"]];
}

@end
