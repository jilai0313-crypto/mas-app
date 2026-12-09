#import "SimDiagnosticsSheet.h"
#import "GeminiUIKit.h"
#import "LocationSimEngine.h"
#import "RouteSimEngine.h"
#import "BackgroundKeepAliveManager.h"
#import <objc/message.h>

@interface SimDiagnosticsSheetViewController ()
@property (nonatomic, strong) UIView *summaryBanner;
@property (nonatomic, strong) UILabel *summaryTitleLabel;
@property (nonatomic, strong) UILabel *summarySubLabel;
@property (nonatomic, strong) UIStackView *cardsStack;
@property (nonatomic, strong) UIButton *stopBtn;
@end

@implementation SimDiagnosticsSheetViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [GeminiTheme sheetCanvasColor];

    UIView *handle = [[UIView alloc] init];
    handle.translatesAutoresizingMaskIntoConstraints = NO;
    handle.backgroundColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.28];
    handle.layer.cornerRadius = 2.5;
    [self.view addSubview:handle];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"定位生效自检仪";
    titleLbl.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    [self.view addSubview:titleLbl];

    GeminiCircleIconButton *closeBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"xmark" pointSize:13.0];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:closeBtn];

    // 顶部状态 Banner（仿参考图顶部圆角 Banner）
    self.summaryBanner = [[UIView alloc] init];
    self.summaryBanner.translatesAutoresizingMaskIntoConstraints = NO;
    self.summaryBanner.layer.cornerRadius = 22.0;
    self.summaryBanner.layer.cornerCurve = kCACornerCurveContinuous;
    [self.view addSubview:self.summaryBanner];

    self.summaryTitleLabel = [[UILabel alloc] init];
    self.summaryTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.summaryTitleLabel.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    self.summaryTitleLabel.textColor = [UIColor whiteColor];
    [self.summaryBanner addSubview:self.summaryTitleLabel];

    self.summarySubLabel = [[UILabel alloc] init];
    self.summarySubLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.summarySubLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    self.summarySubLabel.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.88];
    self.summarySubLabel.numberOfLines = 2;
    [self.summaryBanner addSubview:self.summarySubLabel];

    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];

    self.cardsStack = [[UIStackView alloc] init];
    self.cardsStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardsStack.axis = UILayoutConstraintAxisVertical;
    self.cardsStack.spacing = 10.0;
    [scroll addSubview:self.cardsStack];

    // 底部按钮行
    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.translatesAutoresizingMaskIntoConstraints = NO;
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.spacing = 10.0;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    [self.view addSubview:btnRow];

    UIButton *refreshBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    refreshBtn.backgroundColor = [GeminiTheme chipInactiveBackground];
    refreshBtn.layer.cornerRadius = 22.0;
    refreshBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [refreshBtn setTitle:@"重新探测" forState:UIControlStateNormal];
    [refreshBtn setTitleColor:[GeminiTheme textPrimaryColor] forState:UIControlStateNormal];
    refreshBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    [refreshBtn addTarget:self action:@selector(refreshTapped) forControlEvents:UIControlEventTouchUpInside];
    [refreshBtn gemini_enableSpringTapFeedback];

    self.stopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.stopBtn.backgroundColor = [GeminiTheme accentIndigo];
    self.stopBtn.layer.cornerRadius = 22.0;
    self.stopBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [self.stopBtn setTitle:@"恢复真实定位" forState:UIControlStateNormal];
    [self.stopBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.stopBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    [self.stopBtn addTarget:self action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.stopBtn gemini_enableSpringTapFeedback];

    [btnRow addArrangedSubview:refreshBtn];
    [btnRow addArrangedSubview:self.stopBtn];

    [NSLayoutConstraint activateConstraints:@[
        [handle.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:10.0],
        [handle.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [handle.widthAnchor constraintEqualToConstant:40.0],
        [handle.heightAnchor constraintEqualToConstant:5.0],

        [titleLbl.topAnchor constraintEqualToAnchor:handle.bottomAnchor constant:14.0],
        [titleLbl.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20.0],

        [closeBtn.centerYAnchor constraintEqualToAnchor:titleLbl.centerYAnchor],
        [closeBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-18.0],
        [closeBtn.widthAnchor constraintEqualToConstant:36.0],
        [closeBtn.heightAnchor constraintEqualToConstant:36.0],

        [self.summaryBanner.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:14.0],
        [self.summaryBanner.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
        [self.summaryBanner.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16.0],

        [self.summaryTitleLabel.topAnchor constraintEqualToAnchor:self.summaryBanner.topAnchor constant:16.0],
        [self.summaryTitleLabel.leadingAnchor constraintEqualToAnchor:self.summaryBanner.leadingAnchor constant:18.0],
        [self.summaryTitleLabel.trailingAnchor constraintEqualToAnchor:self.summaryBanner.trailingAnchor constant:-18.0],

        [self.summarySubLabel.topAnchor constraintEqualToAnchor:self.summaryTitleLabel.bottomAnchor constant:4.0],
        [self.summarySubLabel.leadingAnchor constraintEqualToAnchor:self.summaryTitleLabel.leadingAnchor],
        [self.summarySubLabel.trailingAnchor constraintEqualToAnchor:self.summaryTitleLabel.trailingAnchor],
        [self.summarySubLabel.bottomAnchor constraintEqualToAnchor:self.summaryBanner.bottomAnchor constant:-16.0],

        [scroll.topAnchor constraintEqualToAnchor:self.summaryBanner.bottomAnchor constant:12.0],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:btnRow.topAnchor constant:-12.0],

        [self.cardsStack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [self.cardsStack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:16.0],
        [self.cardsStack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-16.0],
        [self.cardsStack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [self.cardsStack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-32.0],

        [btnRow.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
        [btnRow.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16.0],
        [btnRow.heightAnchor constraintEqualToConstant:44.0],
        [btnRow.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-14.0]
    ]];

    [self reloadDiagnostics];
}

- (void)refreshWithSystemLocation:(nullable CLLocation *)loc {
    self.latestSystemLocation = loc;
    if (self.isViewLoaded) {
        [self reloadDiagnostics];
    }
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)refreshTapped {
    if (self.onRequestRefreshLocation) {
        self.onRequestRefreshLocation();
    }
    [self reloadDiagnostics];
}

- (void)stopTapped {
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onRequestStopSimulation) {
            self.onRequestStopSimulation();
        }
    }];
}

- (UIView *)buildDiagnosticCardWithTitle:(NSString *)title
                                  badge:(NSString *)badgeText
                             badgeColor:(UIColor *)badgeColor
                                 detail:(NSString *)detail {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [GeminiTheme cardSurfaceColor];
    card.layer.cornerRadius = 18.0;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.shadowColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.18 alpha:1.0].CGColor;
    card.layer.shadowOpacity = 0.05;
    card.layer.shadowRadius = 8.0;
    card.layer.shadowOffset = CGSizeMake(0, 3);

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.translatesAutoresizingMaskIntoConstraints = NO;
    tLbl.text = title;
    tLbl.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    tLbl.textColor = [GeminiTheme textPrimaryColor];
    [card addSubview:tLbl];

    UILabel *bLbl = [[UILabel alloc] init];
    bLbl.translatesAutoresizingMaskIntoConstraints = NO;
    bLbl.text = [NSString stringWithFormat:@"  %@  ", badgeText];
    bLbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightBold];
    bLbl.textColor = badgeColor;
    bLbl.backgroundColor = [badgeColor colorWithAlphaComponent:0.14];
    bLbl.layer.cornerRadius = 10.0;
    bLbl.layer.masksToBounds = YES;
    [card addSubview:bLbl];

    UILabel *dLbl = [[UILabel alloc] init];
    dLbl.translatesAutoresizingMaskIntoConstraints = NO;
    dLbl.text = detail;
    dLbl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
    dLbl.textColor = [GeminiTheme textSecondaryColor];
    dLbl.numberOfLines = 0;
    [card addSubview:dLbl];

    [NSLayoutConstraint activateConstraints:@[
        [tLbl.topAnchor constraintEqualToAnchor:card.topAnchor constant:13.0],
        [tLbl.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16.0],

        [bLbl.centerYAnchor constraintEqualToAnchor:tLbl.centerYAnchor],
        [bLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14.0],
        [bLbl.heightAnchor constraintEqualToConstant:22.0],

        [dLbl.topAnchor constraintEqualToAnchor:tLbl.bottomAnchor constant:6.0],
        [dLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
        [dLbl.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16.0],
        [dLbl.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-13.0]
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

    // 精确位置权限安全检测（兼容旧 SDK）
    CLAuthorizationStatus auth = [CLLocationManager authorizationStatus];
    BOOL authOK = (auth == kCLAuthorizationStatusAuthorizedAlways || auth == kCLAuthorizationStatusAuthorizedWhenInUse);
    BOOL preciseOK = YES;
    CLLocationManager *tmpMgr = [[CLLocationManager alloc] init];
    SEL accSel = NSSelectorFromString(@"accuracyAuthorization");
    if ([tmpMgr respondsToSelector:accSel]) {
        NSInteger accAuth = ((NSInteger (*)(id, SEL))objc_msgSend)(tmpMgr, accSel);
        preciseOK = (accAuth == 0); // CLAccuracyAuthorizationFullAccuracy = 0
    }

    // 注入 vs 系统回读误差
    CLLocationDistance echoDelta = -1.0;
    if (sim.isSimulating && CLLocationCoordinate2DIsValid(sim.activeWGS84Coordinate) && self.latestSystemLocation) {
        echoDelta = [LocationSimEngine distanceFromCoordinate:sim.activeWGS84Coordinate
                                                 toCoordinate:self.latestSystemLocation.coordinate];
    }

    // 顶部总览 Banner
    if (!clAvailable) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentRose];
        self.summaryTitleLabel.text = @"系统定位引擎不可用";
        self.summarySubLabel.text = @"未加载 CLSimulationManager，请确认使用 ldid-procursus 正确签署 entitlements。";
    } else if (!isSpoofing) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentBlue];
        self.summaryTitleLabel.text = @"当前为系统真实 GPS 定位";
        self.summarySubLabel.text = @"未开启虚拟位置接管；锁点、摇杆或跑步后可在此核验全系统生效状态。";
    } else if (echoDelta >= 0 && echoDelta < 25.0) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentEmerald];
        self.summaryTitleLabel.text = @"全系统虚拟定位已生效";
        self.summarySubLabel.text = [NSString stringWithFormat:@"locationd 回读误差仅 %.1f m，微信 / 地图 / 运动 App 均可同步获取。", echoDelta];
    } else if (echoDelta >= 25.0) {
        self.summaryBanner.backgroundColor = [GeminiTheme accentCoral];
        self.summaryTitleLabel.text = @"回读坐标存在偏差";
        self.summarySubLabel.text = [NSString stringWithFormat:@"注入与系统回读相差 %.0f m，建议点击“重新探测”或重新锁定一次。", echoDelta];
    } else {
        self.summaryBanner.backgroundColor = [GeminiTheme accentIndigo];
        self.summaryTitleLabel.text = @"虚拟定位注入运行中";
        self.summarySubLabel.text = @"正在向 locationd 推送虚拟坐标，等待系统 GPS 回读确认。";
    }

    self.stopBtn.enabled = isSpoofing;
    self.stopBtn.alpha = isSpoofing ? 1.0 : 0.45;

    // 1. CLSimulationManager 引擎状态
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"1. 系统定位守护进程 (locationd)"
                                                                     badge:(clAvailable ? @"正常" : @"异常")
                                                                badgeColor:(clAvailable ? [GeminiTheme accentEmerald] : [GeminiTheme accentRose])
                                                                    detail:(clAvailable ? @"CLSimulationManager 私有通道已就绪，零注入直连系统定位服务。" : @"无法初始化 CLSimulationManager，请检查 Rootless 安装与签名。")]];

    // 2. 定位授权与精确位置
    NSString *permBadge = (authOK && preciseOK) ? @"完整" : (authOK ? @"模糊定位" : @"未授权");
    UIColor *permColor = (authOK && preciseOK) ? [GeminiTheme accentEmerald] : [GeminiTheme accentCoral];
    NSString *permDetail = [NSString stringWithFormat:@"授权状态：%@ · 精确位置：%@",
                            (auth == kCLAuthorizationStatusAuthorizedAlways ? @"始终允许" : (auth == kCLAuthorizationStatusAuthorizedWhenInUse ? @"使用期间允许" : @"未开启")),
                            (preciseOK ? @"已开启" : @"未开启（可能导致地图偏移）")];
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"2. 定位权限与精确位置"
                                                                     badge:permBadge
                                                                badgeColor:permColor
                                                                    detail:permDetail]];

    // 3. 注入 vs 回读实测对比
    NSString *injText = (sim.isSimulating && CLLocationCoordinate2DIsValid(sim.activeWGS84Coordinate))
        ? [NSString stringWithFormat:@"注入(WGS-84)：%.6f, %.6f（海拔 %.0fm / 精度 %.1fm）",
           sim.activeWGS84Coordinate.latitude, sim.activeWGS84Coordinate.longitude, sim.activeAltitude, sim.activeAccuracy]
        : @"注入(WGS-84)：暂无活跃注入";
    NSString *echoText = self.latestSystemLocation
        ? [NSString stringWithFormat:@"系统回读：%.6f, %.6f（距上次刷新 %.1fs）",
           self.latestSystemLocation.coordinate.latitude,
           self.latestSystemLocation.coordinate.longitude,
           fabs([self.latestSystemLocation.timestamp timeIntervalSinceNow])]
        : @"系统回读：暂未收到 CLLocation 回调";
    NSString *deltaBadge = (echoDelta < 0) ? @"待机" : (echoDelta < 25.0 ? [NSString stringWithFormat:@"±%.1fm", echoDelta] : [NSString stringWithFormat:@"偏%.0fm", echoDelta]);
    UIColor *deltaColor = (echoDelta < 0) ? [GeminiTheme textSecondaryColor] : (echoDelta < 25.0 ? [GeminiTheme accentEmerald] : [GeminiTheme accentCoral]);
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"3. 注入坐标 vs 系统回读"
                                                                     badge:deltaBadge
                                                                badgeColor:deltaColor
                                                                    detail:[NSString stringWithFormat:@"%@\n%@", injText, echoText]]];

    // 4. 后台静音保活状态
    BOOL bgAlive = [BackgroundKeepAliveManager sharedManager].isPlaying;
    [self.cardsStack addArrangedSubview:[self buildDiagnosticCardWithTitle:@"4. 后台保活与防断流"
                                                                     badge:(bgAlive ? @"保活中" : @"未激活")
                                                                badgeColor:(bgAlive ? [GeminiTheme accentEmerald] : [GeminiTheme textSecondaryColor])
                                                                    detail:(bgAlive ? @"全局静音会话运行中（支持来电/语音中断后自动恢复），切微信/腾讯地图持续保鲜。" : @"单点锁定后将自动启用后台混音保活；路线模式可在路线工具中按需开启。")]];
}

@end
