#import "MainViewController.h"
#import <MapKit/MapKit.h>
#import <CoreLocation/CoreLocation.h>
#import <QuartzCore/QuartzCore.h>
#import "CoordTransform.h"
#import "LocationSimEngine.h"
#import "RouteSimEngine.h"
#import "GPXRouteParser.h"
#import "FastTileMapView.h"
#import "SimStorageManager.h"
#import "GeminiUIKit.h"
#import "GeminiRouteToolsSheet.h"
#import "GeminiModalSheets.h"
#import "SmartRouteGenerator.h"
#import "BackgroundKeepAliveManager.h"
#import "PlaceSearchSheet.h"
#import "JoystickOverlayView.h"
#import "SimDiagnosticsSheet.h"
#import "SinglePointConfigSheet.h"

typedef NS_ENUM(NSInteger, CrosshairStyleType) {
    CrosshairStyleCross = 0, // 极简十字准心（默认，中心镂空不挡图）
    CrosshairStyleRing = 1,  // 双环瞄准准心
    CrosshairStyleDot = 2    // 精简圆点
};

@interface MainViewController () <FastTileMapViewDelegate, CLLocationManagerDelegate, RouteSimEngineDelegate, UIDocumentPickerDelegate, JoystickOverlayDelegate>

@property (nonatomic, strong) FastTileMapView *mapView;
@property (nonatomic, strong) CLLocationManager *locationManager;
@property (nonatomic, strong) CLGeocoder *geocoder;

// 预热触觉引擎（零延迟反馈）
@property (nonatomic, strong) UIImpactFeedbackGenerator *lightHaptic;
@property (nonatomic, strong) UIImpactFeedbackGenerator *mediumHaptic;
@property (nonatomic, strong) UISelectionFeedbackGenerator *selectionHaptic;

// 顶部 Gemini 悬浮毛玻璃胶囊栏
@property (nonatomic, strong) GeminiGlassView *topSearchPill;
@property (nonatomic, strong) UILabel *topSearchLabel;
@property (nonatomic, strong) GeminiCircleIconButton *topMapStyleBtn;
@property (nonatomic, strong) GeminiCircleIconButton *topDiagBtn;
@property (nonatomic, strong) UIView *activeSimBanner;
@property (nonatomic, strong) CAGradientLayer *activeBannerGrad;
@property (nonatomic, strong) UILabel *activeBannerTitle;
@property (nonatomic, strong) UILabel *activeBannerSub;
@property (nonatomic, strong) UIImageView *activeBannerIcon;
@property (nonatomic, strong) GeminiSegmentedPill *modeSegment;
@property (nonatomic, strong) JoystickOverlayView *joystickView;
@property (nonatomic, strong) UIButton *singleAdvancedBtn;
@property (nonatomic, strong) UIStackView *singleAdvancedRow;
@property (nonatomic, weak, nullable) SimDiagnosticsSheetViewController *presentedDiagSheet;

// 顶部非阻塞轻提示胶囊
@property (nonatomic, strong) GeminiGlassView *bannerView;
@property (nonatomic, strong) UIView *bannerDot;
@property (nonatomic, strong) UILabel *bannerLabel;
@property (nonatomic, assign) uint64_t bannerGeneration;

// 实时坐标紧凑毛玻璃 HUD（支持节流刷新与点击复制）
@property (nonatomic, strong) GeminiGlassView *hudCardView;
@property (nonatomic, strong) UIView *hudStatusDot;
@property (nonatomic, strong) UILabel *liveHudLabel;
@property (nonatomic, assign) CLLocationCoordinate2D lastLiveGPSCoord;
@property (nonatomic, assign) BOOL hasLiveGPSCoord;
@property (nonatomic, assign) CFTimeInterval lastHudUpdateTime;

// 可开关、多样式中心准心
@property (nonatomic, strong) UIView *crosshairContainer;
@property (nonatomic, assign) BOOL crosshairVisible;
@property (nonatomic, assign) CrosshairStyleType crosshairStyle;

// 右侧折叠式极简毛玻璃工具胶囊
@property (nonatomic, strong) GeminiGlassView *rightDockView;
@property (nonatomic, strong) UIButton *dockToggleBtn;
@property (nonatomic, strong) UIStackView *dockMenuStack;
@property (nonatomic, assign) BOOL dockExpanded;
@property (nonatomic, strong) UIButton *mapTypeBtn;
@property (nonatomic, strong) UIButton *crosshairDockBtn;
@property (nonatomic, assign) BOOL manualDrawEnabled;

// 单点与路线数据
@property (nonatomic, assign) CLLocationCoordinate2D selectedMapCoord;
@property (nonatomic, copy) NSString *selectedAddress;
@property (nonatomic, strong) NSMutableArray<NSValue *> *waypoints;
@property (nonatomic, strong) NSArray<NSValue *> *plannedRouteCoords;
@property (nonatomic, assign) NSInteger lastNotifiedLap;

// 开关与变异参数状态
@property (nonatomic, assign) BOOL gcjConvertEnabled;
@property (nonatomic, assign) BOOL roadSnapEnabled;
@property (nonatomic, assign) BOOL closedLoopEnabled;
@property (nonatomic, assign) BOOL trafficStopEnabled;
@property (nonatomic, assign) BOOL organicVariationEnabled;
@property (nonatomic, assign) BOOL randomizeStartPointEnabled;
@property (nonatomic, assign) double maxLateralDriftMeters;
@property (nonatomic, assign) NSInteger configuredLaps;
@property (nonatomic, assign) BOOL pendingImportSourceIsWGS84;
@property (nonatomic, assign) BOOL panelCollapsed;
@property (nonatomic, strong) NSLayoutConstraint *panelBottomConstraint;

// 底部 Gemini 同心圆角悬浮毛玻璃控制卡
@property (nonatomic, strong) GeminiGlassView *panelView;
@property (nonatomic, strong) GeminiGlassView *floatingLocateCard;
@property (nonatomic, strong) UIView *panelBodyContainer;
@property (nonatomic, strong) GeminiSparkleBadge *statusBadge;
@property (nonatomic, strong) UIButton *topRightActionBtn;
@property (nonatomic, strong) UIButton *collapseBtn;
@property (nonatomic, strong) UILabel *addressLabel;
@property (nonatomic, strong) UILabel *coordLabel;
@property (nonatomic, strong) GeminiProgressBar *runProgressBar;
@property (nonatomic, strong) UIButton *gcjToggleBtn;

@property (nonatomic, strong) UIStackView *routeControlsStack;
@property (nonatomic, strong) GeminiSegmentedPill *speedSegment;
@property (nonatomic, strong) UISlider *speedSlider;
@property (nonatomic, strong) UILabel *speedValueLabel;
@property (nonatomic, strong) UIButton *profileSelectBtn;
@property (nonatomic, strong) UILabel *cadenceStatsLabel;
@property (nonatomic, strong) GeminiProgressBar *cadenceProgressBar;

@property (nonatomic, strong) UIButton *roadSnapBtn;
@property (nonatomic, strong) UIButton *closedLoopBtn;
@property (nonatomic, strong) UIButton *trafficStopBtn;
@property (nonatomic, strong) UIButton *lapsButton;

// v3.0 拟真多圈变异控制行
@property (nonatomic, strong) UIButton *organicVarBtn;
@property (nonatomic, strong) UIButton *randomStartBtn;
@property (nonatomic, strong) UIButton *driftWidthBtn;

@property (nonatomic, strong) GeminiGradientButton *startButton;
@property (nonatomic, strong) UIButton *stopButton;
@property (nonatomic, assign) BOOL hasCenteredInitialLocation;
@property (nonatomic, assign) BOOL hasUserSelectedCustomPoint;
@property (nonatomic, assign) uint64_t geocodeGeneration;
@property (nonatomic, assign) BOOL hasCheckedResumeCheckpoint;
@property (nonatomic, assign) BOOL followRunnerEnabled;
@property (nonatomic, assign) BOOL backgroundKeepAliveEnabled;
@property (nonatomic, strong) GeminiGlassView *followRunnerCard;
@property (nonatomic, strong) UIButton *followRunnerBtn;
@property (nonatomic, copy) NSString *activeRouteName;

#pragma mark - v3.4 全局搜索 / 定位自检仪 / 高级参数 / 虚拟摇杆 / GPX 导出

- (void)openPlaceSearchAction {
    [self triggerLightHaptic];
    PlaceSearchSheetViewController *sheet = [[PlaceSearchSheetViewController alloc] init];
    sheet.searchRegion = [self.mapView currentMKRegion];
    sheet.gcjConvertEnabled = self.gcjConvertEnabled;
    __weak typeof(self) weakSelf = self;
    sheet.onSelectCoordinate = ^(CLLocationCoordinate2D mapCoord, NSString *displayName, BOOL lockImmediately) {
        if (!weakSelf) return;
        weakSelf.selectedAddress = displayName;
        [weakSelf selectMapCoordinate:mapCoord centerMap:YES];
        weakSelf.topSearchLabel.text = displayName;
        if (lockImmediately) {
            if ([weakSelf isRouteMode]) {
                [weakSelf.modeSegment setSelectedSegmentIndex:0 animated:YES];
                [weakSelf refreshUIForCurrentModeAnimated:YES];
            }
            [weakSelf commitSinglePointLockWithWGS84:[weakSelf effectiveWGS84Coordinate]];
        }
    };
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showDiagnosticsAction {
    [self triggerLightHaptic];
    SimDiagnosticsSheetViewController *diag = [[SimDiagnosticsSheetViewController alloc] init];
    if (self.hasLiveGPSCoord) {
        diag.latestSystemLocation = [[CLLocation alloc] initWithLatitude:self.lastLiveGPSCoord.latitude
                                                               longitude:self.lastLiveGPSCoord.longitude];
    }
    __weak typeof(self) weakSelf = self;
    diag.onRequestRefreshLocation = ^{
        [weakSelf.locationManager stopUpdatingLocation];
        [weakSelf.locationManager startUpdatingLocation];
    };
    diag.onRequestStopSimulation = ^{
        [weakSelf stopAction];
    };
    self.presentedDiagSheet = diag;
    [self presentViewController:diag animated:YES completion:nil];
}

- (void)showSinglePointConfigAction {
    [self triggerLightHaptic];
    SinglePointConfigSheetViewController *cfg = [[SinglePointConfigSheetViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    cfg.onSettingsChanged = ^(double altitude, double accuracy, LocationJitterMode jitterMode, BOOL autoDarkMap) {
        if (!weakSelf) return;
        weakSelf.mapView.autoDarkMapEnabled = autoDarkMap;
        if ([LocationSimEngine sharedEngine].isSimulating && ![RouteSimEngine sharedEngine].isRunning) {
            [weakSelf commitSinglePointLockWithWGS84:[weakSelf effectiveWGS84Coordinate]];
        } else {
            [weakSelf showBannerWithText:@"单点高级参数已保存" accentColor:[GeminiTheme accentIndigo]];
        }
    };
    [self presentViewController:cfg animated:YES completion:nil];
}

- (void)joystickDidMoveWithEastMeters:(double)eastMeters
                          northMeters:(double)northMeters
                             speedMPS:(double)speedMPS
                        courseDegrees:(double)courseDegrees {
    LocationSimEngine *sim = [LocationSimEngine sharedEngine];
    if (!sim.isSimulating) {
        self.selectedMapCoord = self.mapView.centerCoordinate;
        self.hasUserSelectedCustomPoint = YES;
        CLLocationCoordinate2D wgs = [self effectiveWGS84Coordinate];
        SimStorageManager *store = [SimStorageManager sharedManager];
        [sim startSimulationWithWGS84Coordinate:wgs
                                       altitude:store.singlePointAltitude
                             horizontalAccuracy:store.singlePointAccuracy
                                     jitterMode:LocationJitterModeStationary
                                   locationName:@"摇杆实时移动"
                                          error:nil];
    }
    NSError *err = nil;
    if ([sim nudgeByEastMeters:eastMeters northMeters:northMeters speed:speedMPS course:courseDegrees error:&err]) {
        CLLocationCoordinate2D mc = self.gcjConvertEnabled ? [CoordTransform wgs84ToGcj02:sim.activeWGS84Coordinate] : sim.activeWGS84Coordinate;
        self.selectedMapCoord = mc;
        [self.mapView setCenterCoordinate:mc animated:NO];
        [self updateCoordinateDisplay];
        [self updateStatusBadge];
    }
}

- (void)exportCurrentRouteAsGPX {
    if (self.plannedRouteCoords.count < 2) {
        [self showBannerWithText:@"当前没有可导出的路线" accentColor:[GeminiTheme accentCoral]];
        return;
    }
    NSString *name = (self.activeRouteName.length > 0) ? self.activeRouteName : @"Mas_Route";
    NSString *gpx = [GPXRouteParser gpxStringFromMapCoordinates:self.plannedRouteCoords
                                                      routeName:name
                                             convertGCJ02ToWGS84:self.gcjConvertEnabled];
    NSString *safeFile = [[name stringByReplacingOccurrencesOfString:@"/" withString:@"_"]
                          stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    NSString *outPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.gpx", safeFile]];
    [gpx writeToFile:outPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSURL *fileURL = [NSURL fileURLWithPath:outPath];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[fileURL] applicationActivities:nil];
    [self presentViewController:share animated:YES completion:nil];
}

@end

@implementation MainViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    self.lightHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    self.mediumHaptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    self.selectionHaptic = [[UISelectionFeedbackGenerator alloc] init];
    [self.lightHaptic prepare];

    SimStorageManager *store = [SimStorageManager sharedManager];
    self.geocoder = [[CLGeocoder alloc] init];
    self.waypoints = [NSMutableArray array];
    self.gcjConvertEnabled = store.gcjConvertEnabled;
    self.roadSnapEnabled = NO;
    self.closedLoopEnabled = store.closedLoopEnabled;
    self.trafficStopEnabled = store.trafficStopEnabled;
    self.organicVariationEnabled = store.organicVariationEnabled;
    self.randomizeStartPointEnabled = store.randomizeStartPointEnabled;
    self.maxLateralDriftMeters = store.maxLateralDriftMeters;
    self.configuredLaps = store.configuredLaps;
    self.manualDrawEnabled = NO;
    self.pendingImportSourceIsWGS84 = YES;
    self.crosshairVisible = store.crosshairVisible;
    self.crosshairStyle = (CrosshairStyleType)store.crosshairStyle;
    self.lastNotifiedLap = 1;
    self.followRunnerEnabled = store.followRunnerEnabled;
    self.backgroundKeepAliveEnabled = store.backgroundKeepAliveEnabled;
    self.activeRouteName = @"自定义路线";

    self.selectedMapCoord = CLLocationCoordinate2DMake(39.9087, 116.3975);
    self.selectedAddress = @"拖动地图对准准心，或点击地图选点";

    RouteSimEngine *engine = [RouteSimEngine sharedEngine];
    engine.delegate = self;
    engine.transportMode = (RouteTransportMode)store.transportMode;
    engine.runnerProfile = (RunnerProfileType)store.runnerProfile;
    engine.closedLoopEnabled = self.closedLoopEnabled;
    engine.targetLaps = self.configuredLaps;
    engine.trafficStopEnabled = self.trafficStopEnabled;
    engine.convertGCJ02ToWGS84 = self.gcjConvertEnabled;
    engine.organicVariationEnabled = self.organicVariationEnabled;
    engine.randomizeStartPointEnabled = self.randomizeStartPointEnabled;
    engine.maxLateralDriftMeters = self.maxLateralDriftMeters;
    engine.backgroundKeepAliveEnabled = self.backgroundKeepAliveEnabled;

    [self setupMapView];
    self.mapView.mapStyle = (FastTileMapStyle)store.mapStyle;
    self.mapView.autoDarkMapEnabled = store.autoDarkMapEnabled;
    [self setupCrosshair];
    [self setupTopBar];
    [self setupLiveHudCard];
    [self setupRightFloatingDock];
    [self setupBottomGeminiSheet];
    [self setupBottomRightLocateButton];
    [self setupFloatingBanner];
    [self setupLocationManager];

    [self.mapView setCenterCoordinate:self.selectedMapCoord zoomLevel:15.5 animated:NO];
    [self.mapView setSelectedPinCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
    [self updateCoordinateDisplay];
    // 启动时静默预载最近一次存档路线，切到「路线模拟」立即可用，无需重复导入
    NSDictionary *latestSaved = [[SimStorageManager sharedManager] loadSavedRoutes].firstObject;
    if (latestSaved) {
        NSArray *packed = latestSaved[@"coords"];
        NSMutableArray<NSValue *> *restored = [NSMutableArray arrayWithCapacity:packed.count];
        for (NSArray *pair in packed) {
            if ([pair isKindOfClass:[NSArray class]] && pair.count >= 2) {
                [restored addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake([pair[0] doubleValue], [pair[1] doubleValue])]];
            }
        }
        if (restored.count >= 2) {
            self.plannedRouteCoords = [restored copy];
            self.activeRouteName = latestSaved[@"name"] ?: @"上次路线";
            [self.mapView setRouteCoordinates:self.plannedRouteCoords];
        }
    }
    [[LocationSimEngine sharedEngine] restorePersistedStateIfNeeded];
    if ([LocationSimEngine sharedEngine].isSimulating && CLLocationCoordinate2DIsValid([LocationSimEngine sharedEngine].activeWGS84Coordinate)) {
        CLLocationCoordinate2D wgs = [LocationSimEngine sharedEngine].activeWGS84Coordinate;
        CLLocationCoordinate2D mc = self.gcjConvertEnabled ? [CoordTransform wgs84ToGcj02:wgs] : wgs;
        self.selectedMapCoord = mc;
        self.hasUserSelectedCustomPoint = YES;
        self.hasCenteredInitialLocation = YES;
        if ([LocationSimEngine sharedEngine].activeLocationName.length > 0) {
            self.selectedAddress = [LocationSimEngine sharedEngine].activeLocationName;
        }
        [self.mapView setCenterCoordinate:mc zoomLevel:15.5 animated:NO];
        [self updateCoordinateDisplay];
    }
    [self refreshUIForCurrentModeAnimated:NO];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.hasCheckedResumeCheckpoint) {
        self.hasCheckedResumeCheckpoint = YES;
        [self checkAndOfferResumeCheckpoint];
    }
}

- (void)checkAndOfferResumeCheckpoint {
    if ([RouteSimEngine sharedEngine].isRunning) return;
    NSDictionary *snap = [[SimStorageManager sharedManager] loadRunCheckpoint];
    if (!snap) return;
    double savedAt = [snap[@"savedAt"] doubleValue];
    if (savedAt > 0 && ([[NSDate date] timeIntervalSince1970] - savedAt) > 86400.0) {
        [[SimStorageManager sharedManager] clearRunCheckpoint];
        return;
    }
    NSInteger lap = [snap[@"currentLap"] integerValue];
    NSInteger target = [snap[@"targetLaps"] integerValue];
    double km = [snap[@"cumulativeDistance"] doubleValue] / 1000.0;
    NSString *title = snap[@"routeTitle"] ?: @"上次路线";

    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = @"发现未完成的跑步进度";
    modal.modalSubtitle = [NSString stringWithFormat:@"%@ · 第 %ld/%ld 圈 · 已累计 %.2f km，是否从断点继续？",
                           title, (long)lap, (long)target, km];
    modal.headerSymbol = @"arrow.clockwise.circle.fill";
    modal.fields = @[];
    modal.confirmTitle = @"继续跑";
    modal.secondaryConfirmTitle = @"放弃进度";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *values) {
        if (!weakSelf) return;
        [weakSelf.modeSegment setSelectedSegmentIndex:2 animated:YES];
        NSArray *packed = snap[@"coords"];
        NSMutableArray<NSValue *> *coords = [NSMutableArray array];
        for (NSArray *pair in packed) {
            if ([pair isKindOfClass:[NSArray class]] && pair.count >= 2) {
                [coords addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake([pair[0] doubleValue], [pair[1] doubleValue])]];
            }
        }
        if (coords.count >= 2) {
            weakSelf.plannedRouteCoords = [coords copy];
            [weakSelf.mapView setRouteCoordinates:coords];
            [weakSelf.mapView fitCoordinates:coords];
        }
        if ([[RouteSimEngine sharedEngine] resumeFromCheckpoint:snap]) {
            [weakSelf refreshUIForCurrentModeAnimated:YES];
            [weakSelf showBannerWithText:[NSString stringWithFormat:@"已恢复第 %ld 圈继续推进", (long)lap] accentColor:[GeminiTheme accentEmerald]];
        }
    };
    modal.onSecondaryConfirm = ^(NSArray<NSString *> *values) {
        [[SimStorageManager sharedManager] clearRunCheckpoint];
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (BOOL)isJoystickMode {
    return self.modeSegment.selectedSegmentIndex == 1;
}

- (BOOL)isRouteMode {
    return self.modeSegment.selectedSegmentIndex == 2;
}

#pragma mark - 触觉反馈与非阻塞顶部轻提示

- (void)triggerLightHaptic {
    [self.lightHaptic impactOccurred];
    [self.lightHaptic prepare];
}

- (void)triggerMediumHaptic {
    [self.mediumHaptic impactOccurred];
    [self.mediumHaptic prepare];
}

- (void)triggerSelectionHaptic {
    [self.selectionHaptic selectionChanged];
    [self.selectionHaptic prepare];
}

- (UIImage *)symbolImageNamed:(NSString *)name pointSize:(CGFloat)size weight:(UIImageSymbolWeight)weight {
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:size weight:weight];
    return [UIImage systemImageNamed:name withConfiguration:cfg];
}

- (void)setupFloatingBanner {
    self.bannerView = [[GeminiGlassView alloc] initWithCornerRadius:18.0 elevated:YES];
    self.bannerView.alpha = 0.0;
    self.bannerView.userInteractionEnabled = NO;
    [self.view addSubview:self.bannerView];

    self.bannerDot = [[UIView alloc] init];
    self.bannerDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.bannerDot.layer.cornerRadius = 4.0;
    self.bannerDot.backgroundColor = [GeminiTheme accentEmerald];
    [self.bannerView.contentView addSubview:self.bannerDot];

    self.bannerLabel = [[UILabel alloc] init];
    self.bannerLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.bannerLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    self.bannerLabel.textColor = [GeminiTheme textPrimaryColor];
    self.bannerLabel.numberOfLines = 2;
    [self.bannerView.contentView addSubview:self.bannerLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.bannerView.topAnchor constraintEqualToAnchor:self.topSearchPill.bottomAnchor constant:10.0],
        [self.bannerView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.bannerView.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:20.0],
        [self.bannerView.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-20.0],

        [self.bannerDot.leadingAnchor constraintEqualToAnchor:self.bannerView.contentView.leadingAnchor constant:13.0],
        [self.bannerDot.centerYAnchor constraintEqualToAnchor:self.bannerView.contentView.centerYAnchor],
        [self.bannerDot.widthAnchor constraintEqualToConstant:8.0],
        [self.bannerDot.heightAnchor constraintEqualToConstant:8.0],

        [self.bannerLabel.topAnchor constraintEqualToAnchor:self.bannerView.contentView.topAnchor constant:9.5],
        [self.bannerLabel.bottomAnchor constraintEqualToAnchor:self.bannerView.contentView.bottomAnchor constant:-9.5],
        [self.bannerLabel.leadingAnchor constraintEqualToAnchor:self.bannerDot.trailingAnchor constant:8.0],
        [self.bannerLabel.trailingAnchor constraintEqualToAnchor:self.bannerView.contentView.trailingAnchor constant:-14.0]
    ]];
}

- (void)showBannerWithText:(NSString *)text accentColor:(UIColor *)color {
    self.bannerGeneration += 1;
    uint64_t currentGen = self.bannerGeneration;

    self.bannerLabel.text = text;
    self.bannerDot.backgroundColor = color ?: [GeminiTheme accentBlue];
    self.bannerView.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.94, 0.94),
                                                        CGAffineTransformMakeTranslation(0, -12.0));

    [UIView animateWithDuration:0.32
                          delay:0.0
         usingSpringWithDamping:0.80
          initialSpringVelocity:0.45
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.bannerView.alpha = 1.0;
        self.bannerView.transform = CGAffineTransformIdentity;
    } completion:nil];

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || weakSelf.bannerGeneration != currentGen) return;
        [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
            weakSelf.bannerView.alpha = 0.0;
            weakSelf.bannerView.transform = CGAffineTransformConcat(CGAffineTransformMakeScale(0.96, 0.96),
                                                                    CGAffineTransformMakeTranslation(0, -8.0));
        } completion:nil];
    });
}

#pragma mark - Gemini 风格胶囊开关按钮工厂

- (UIButton *)createTogglePillButtonWithAction:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    btn.titleLabel.adjustsFontSizeToFitWidth = YES;
    btn.titleLabel.minimumScaleFactor = 0.82;
    btn.layer.cornerRadius = 11.0;
    btn.layer.cornerCurve = kCACornerCurveContinuous;
    btn.clipsToBounds = YES;
    btn.contentEdgeInsets = UIEdgeInsetsMake(5, 7, 5, 7);
    btn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [btn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];
    return btn;
}

- (void)styleToggleButton:(UIButton *)btn
                    title:(NSString *)title
               symbolName:(nullable NSString *)symbolName
                     isOn:(BOOL)isOn
              activeColor:(UIColor *)activeColor {
    [btn setTitle:title forState:UIControlStateNormal];
    if (symbolName.length > 0) {
        UIImage *img = [self symbolImageNamed:symbolName pointSize:11.0 weight:UIImageSymbolWeightSemibold];
        [btn setImage:img forState:UIControlStateNormal];
    }
    UIColor *accent = activeColor ?: [GeminiTheme accentBlue];
    if (isOn) {
        btn.backgroundColor = [accent colorWithAlphaComponent:0.15];
        [btn setTitleColor:accent forState:UIControlStateNormal];
        btn.tintColor = accent;
        btn.layer.borderWidth = 0.6;
        btn.layer.borderColor = [accent colorWithAlphaComponent:0.28].CGColor;
    } else {
        btn.backgroundColor = [GeminiTheme chipInactiveBackground];
        [btn setTitleColor:[GeminiTheme textSecondaryColor] forState:UIControlStateNormal];
        btn.tintColor = [GeminiTheme textSecondaryColor];
        btn.layer.borderWidth = 0.0;
    }
}

- (void)refreshToggleButtons {
    [self styleToggleButton:self.roadSnapBtn title:@"贴路" symbolName:@"road.lanes" isOn:self.roadSnapEnabled activeColor:[GeminiTheme accentEmerald]];
    [self styleToggleButton:self.closedLoopBtn title:@"闭环" symbolName:@"repeat" isOn:self.closedLoopEnabled activeColor:[GeminiTheme accentEmerald]];
    [self styleToggleButton:self.trafficStopBtn title:@"红灯" symbolName:@"light.beacon.max" isOn:self.trafficStopEnabled activeColor:[GeminiTheme accentEmerald]];
    [self styleToggleButton:self.organicVarBtn title:@"拟真变道" symbolName:@"waveform.path" isOn:self.organicVariationEnabled activeColor:[GeminiTheme accentCoral]];
    [self styleToggleButton:self.randomStartBtn title:@"随机起点" symbolName:@"shuffle" isOn:self.randomizeStartPointEnabled activeColor:[GeminiTheme accentIndigo]];
    [self styleToggleButton:self.gcjToggleBtn title:@"国内地图自动纠偏 (GCJ-02 → WGS-84)" symbolName:@"globe.asia.australia.fill" isOn:self.gcjConvertEnabled activeColor:[GeminiTheme accentBlue]];

    NSString *driftTitle = [NSString stringWithFormat:@"±%.1fm", self.maxLateralDriftMeters];
    [self.driftWidthBtn setTitle:driftTitle forState:UIControlStateNormal];
    [self.driftWidthBtn setImage:[self symbolImageNamed:@"arrow.left.and.right" pointSize:10.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    self.driftWidthBtn.alpha = self.organicVariationEnabled ? 1.0 : 0.45;
}

#pragma mark - 1. 全屏原生瓦片地图与可开关十字准心

- (void)setupMapView {
    self.mapView = [[FastTileMapView alloc] initWithFrame:self.view.bounds];
    self.mapView.translatesAutoresizingMaskIntoConstraints = NO;
    self.mapView.delegate = self;
    [self.view addSubview:self.mapView];

    [NSLayoutConstraint activateConstraints:@[
        [self.mapView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.mapView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.mapView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.mapView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
}

- (void)setupCrosshair {
    self.crosshairContainer = [[UIView alloc] init];
    self.crosshairContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.crosshairContainer.userInteractionEnabled = NO;
    [self.view addSubview:self.crosshairContainer];

    [NSLayoutConstraint activateConstraints:@[
        [self.crosshairContainer.centerXAnchor constraintEqualToAnchor:self.mapView.centerXAnchor],
        [self.crosshairContainer.centerYAnchor constraintEqualToAnchor:self.mapView.centerYAnchor],
        [self.crosshairContainer.widthAnchor constraintEqualToConstant:36.0],
        [self.crosshairContainer.heightAnchor constraintEqualToConstant:36.0]
    ]];

    [self rebuildCrosshairAppearance];
}

- (void)rebuildCrosshairAppearance {
    for (UIView *sub in [self.crosshairContainer.subviews copy]) {
        [sub removeFromSuperview];
    }
    self.crosshairContainer.hidden = !self.crosshairVisible;
    if (!self.crosshairVisible) return;

    UIColor *accent = [GeminiTheme accentIndigo];
    UIColor *halo = [[UIColor whiteColor] colorWithAlphaComponent:0.92];

    if (self.crosshairStyle == CrosshairStyleCross) {
        NSArray<NSValue *> *bars = @[
            [NSValue valueWithCGRect:CGRectMake(17.0, 2.0, 2.0, 12.0)],
            [NSValue valueWithCGRect:CGRectMake(17.0, 22.0, 2.0, 12.0)],
            [NSValue valueWithCGRect:CGRectMake(2.0, 17.0, 12.0, 2.0)],
            [NSValue valueWithCGRect:CGRectMake(22.0, 17.0, 12.0, 2.0)]
        ];
        for (NSValue *v in bars) {
            CGRect r = [v CGRectValue];
            UIView *bg = [[UIView alloc] initWithFrame:CGRectInset(r, -0.8, -0.8)];
            bg.backgroundColor = halo;
            bg.layer.cornerRadius = 1.4;
            [self.crosshairContainer addSubview:bg];

            UIView *fg = [[UIView alloc] initWithFrame:r];
            fg.backgroundColor = accent;
            fg.layer.cornerRadius = 1.0;
            [self.crosshairContainer addSubview:fg];
        }
    } else if (self.crosshairStyle == CrosshairStyleRing) {
        UIView *ring = [[UIView alloc] initWithFrame:CGRectMake(4.0, 4.0, 28.0, 28.0)];
        ring.backgroundColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.08];
        ring.layer.cornerRadius = 14.0;
        ring.layer.borderWidth = 1.6;
        ring.layer.borderColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.85].CGColor;
        [self.crosshairContainer addSubview:ring];

        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(15.5, 15.5, 5.0, 5.0)];
        dot.backgroundColor = accent;
        dot.layer.cornerRadius = 2.5;
        [self.crosshairContainer addSubview:dot];
    } else {
        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(14.0, 14.0, 8.0, 8.0)];
        dot.backgroundColor = accent;
        dot.layer.cornerRadius = 4.0;
        dot.layer.borderWidth = 1.5;
        dot.layer.borderColor = halo.CGColor;
        [self.crosshairContainer addSubview:dot];
    }
}

#pragma mark - 2. 顶部苹果风悬浮搜索胶囊 + 圆形功能钮 + 激活态 Banner

- (void)setupTopBar {
    // 左侧可点击地点搜索胶囊
    self.topSearchPill = [[GeminiGlassView alloc] initWithCornerRadius:21.0 elevated:YES];
    [self.view addSubview:self.topSearchPill];

    UITapGestureRecognizer *searchTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openPlaceSearchAction)];
    [self.topSearchPill addGestureRecognizer:searchTap];

    UIImageView *magIcon = [[UIImageView alloc] initWithImage:[self symbolImageNamed:@"magnifyingglass" pointSize:14.5 weight:UIImageSymbolWeightSemibold]];
    magIcon.translatesAutoresizingMaskIntoConstraints = NO;
    magIcon.tintColor = [GeminiTheme accentIndigo];
    [self.topSearchPill.contentView addSubview:magIcon];

    self.topSearchLabel = [[UILabel alloc] init];
    self.topSearchLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.topSearchLabel.text = @"Mas · 搜索地点、POI 或坐标";
    self.topSearchLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    self.topSearchLabel.textColor = [GeminiTheme textPrimaryColor];
    [self.topSearchPill.contentView addSubview:self.topSearchLabel];

    // 右侧两枚 42pt 悬浮圆形按钮（底图切换 + 定位生效自检仪）
    self.topMapStyleBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"map.fill" pointSize:16.0];
    [self.topMapStyleBtn addTarget:self action:@selector(showMapStylePickerAction) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.topMapStyleBtn];

    self.topDiagBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"waveform.path.ecg" pointSize:16.0];
    self.topDiagBtn.showStatusDot = YES;
    self.topDiagBtn.statusDotColor = [UIColor systemGrayColor];
    [self.topDiagBtn addTarget:self action:@selector(showDiagnosticsAction) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.topDiagBtn];

    // 激活态靛蓝渐变 Banner（仿参考图顶部圆角 Banner，平时收起不挡地图）
    self.activeSimBanner = [[UIView alloc] init];
    self.activeSimBanner.translatesAutoresizingMaskIntoConstraints = NO;
    self.activeSimBanner.layer.cornerRadius = 20.0;
    self.activeSimBanner.layer.cornerCurve = kCACornerCurveContinuous;
    self.activeSimBanner.clipsToBounds = YES;
    self.activeSimBanner.hidden = YES;
    [self.view addSubview:self.activeSimBanner];

    self.activeBannerGrad = [CAGradientLayer layer];
    self.activeBannerGrad.startPoint = CGPointMake(0.0, 0.2);
    self.activeBannerGrad.endPoint = CGPointMake(1.0, 0.8);
    self.activeBannerGrad.colors = [GeminiTheme primaryGradientCGColors];
    [self.activeSimBanner.layer insertSublayer:self.activeBannerGrad atIndex:0];

    UIView *iconCircle = [[UIView alloc] init];
    iconCircle.translatesAutoresizingMaskIntoConstraints = NO;
    iconCircle.backgroundColor = [[UIColor whiteColor] colorWithAlphaComponent:0.18];
    iconCircle.layer.cornerRadius = 17.0;
    [self.activeSimBanner addSubview:iconCircle];

    self.activeBannerIcon = [[UIImageView alloc] initWithImage:[self symbolImageNamed:@"location.fill" pointSize:14.5 weight:UIImageSymbolWeightSemibold]];
    self.activeBannerIcon.translatesAutoresizingMaskIntoConstraints = NO;
    self.activeBannerIcon.tintColor = [UIColor whiteColor];
    [iconCircle addSubview:self.activeBannerIcon];

    self.activeBannerTitle = [[UILabel alloc] init];
    self.activeBannerTitle.translatesAutoresizingMaskIntoConstraints = NO;
    self.activeBannerTitle.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightBold];
    self.activeBannerTitle.textColor = [UIColor whiteColor];
    [self.activeSimBanner addSubview:self.activeBannerTitle];

    self.activeBannerSub = [[UILabel alloc] init];
    self.activeBannerSub.translatesAutoresizingMaskIntoConstraints = NO;
    self.activeBannerSub.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightMedium];
    self.activeBannerSub.textColor = [[UIColor whiteColor] colorWithAlphaComponent:0.86];
    [self.activeSimBanner addSubview:self.activeBannerSub];

    UIButton *bannerStopBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    bannerStopBtn.translatesAutoresizingMaskIntoConstraints = NO;
    bannerStopBtn.backgroundColor = [UIColor whiteColor];
    [bannerStopBtn setTitle:@"停止" forState:UIControlStateNormal];
    [bannerStopBtn setTitleColor:[GeminiTheme accentIndigo] forState:UIControlStateNormal];
    bannerStopBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
    bannerStopBtn.layer.cornerRadius = 14.0;
    bannerStopBtn.layer.cornerCurve = kCACornerCurveContinuous;
    [bannerStopBtn addTarget:self action:@selector(stopAction) forControlEvents:UIControlEventTouchUpInside];
    [bannerStopBtn gemini_enableSpringTapFeedback];
    [self.activeSimBanner addSubview:bannerStopBtn];

    [NSLayoutConstraint activateConstraints:@[
        [self.topSearchPill.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8.0],
        [self.topSearchPill.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14.0],
        [self.topSearchPill.heightAnchor constraintEqualToConstant:42.0],

        [self.topMapStyleBtn.centerYAnchor constraintEqualToAnchor:self.topSearchPill.centerYAnchor],
        [self.topMapStyleBtn.leadingAnchor constraintEqualToAnchor:self.topSearchPill.trailingAnchor constant:8.0],
        [self.topMapStyleBtn.widthAnchor constraintEqualToConstant:42.0],
        [self.topMapStyleBtn.heightAnchor constraintEqualToConstant:42.0],

        [self.topDiagBtn.centerYAnchor constraintEqualToAnchor:self.topSearchPill.centerYAnchor],
        [self.topDiagBtn.leadingAnchor constraintEqualToAnchor:self.topMapStyleBtn.trailingAnchor constant:8.0],
        [self.topDiagBtn.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14.0],
        [self.topDiagBtn.widthAnchor constraintEqualToConstant:42.0],
        [self.topDiagBtn.heightAnchor constraintEqualToConstant:42.0],

        [magIcon.leadingAnchor constraintEqualToAnchor:self.topSearchPill.contentView.leadingAnchor constant:14.0],
        [magIcon.centerYAnchor constraintEqualToAnchor:self.topSearchPill.contentView.centerYAnchor],
        [magIcon.widthAnchor constraintEqualToConstant:16.0],
        [magIcon.heightAnchor constraintEqualToConstant:16.0],

        [self.topSearchLabel.leadingAnchor constraintEqualToAnchor:magIcon.trailingAnchor constant:8.0],
        [self.topSearchLabel.trailingAnchor constraintEqualToAnchor:self.topSearchPill.contentView.trailingAnchor constant:-12.0],
        [self.topSearchLabel.centerYAnchor constraintEqualToAnchor:self.topSearchPill.contentView.centerYAnchor],

        [self.activeSimBanner.topAnchor constraintEqualToAnchor:self.topSearchPill.bottomAnchor constant:8.0],
        [self.activeSimBanner.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14.0],
        [self.activeSimBanner.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-14.0],
        [self.activeSimBanner.heightAnchor constraintEqualToConstant:54.0],

        [iconCircle.leadingAnchor constraintEqualToAnchor:self.activeSimBanner.leadingAnchor constant:12.0],
        [iconCircle.centerYAnchor constraintEqualToAnchor:self.activeSimBanner.centerYAnchor],
        [iconCircle.widthAnchor constraintEqualToConstant:34.0],
        [iconCircle.heightAnchor constraintEqualToConstant:34.0],

        [self.activeBannerIcon.centerXAnchor constraintEqualToAnchor:iconCircle.centerXAnchor],
        [self.activeBannerIcon.centerYAnchor constraintEqualToAnchor:iconCircle.centerYAnchor],

        [bannerStopBtn.trailingAnchor constraintEqualToAnchor:self.activeSimBanner.trailingAnchor constant:-12.0],
        [bannerStopBtn.centerYAnchor constraintEqualToAnchor:self.activeSimBanner.centerYAnchor],
        [bannerStopBtn.widthAnchor constraintEqualToConstant:58.0],
        [bannerStopBtn.heightAnchor constraintEqualToConstant:28.0],

        [self.activeBannerTitle.topAnchor constraintEqualToAnchor:self.activeSimBanner.topAnchor constant:10.0],
        [self.activeBannerTitle.leadingAnchor constraintEqualToAnchor:iconCircle.trailingAnchor constant:10.0],
        [self.activeBannerTitle.trailingAnchor constraintEqualToAnchor:bannerStopBtn.leadingAnchor constant:-8.0],

        [self.activeBannerSub.topAnchor constraintEqualToAnchor:self.activeBannerTitle.bottomAnchor constant:2.0],
        [self.activeBannerSub.leadingAnchor constraintEqualToAnchor:self.activeBannerTitle.leadingAnchor],
        [self.activeBannerSub.trailingAnchor constraintEqualToAnchor:self.activeBannerTitle.trailingAnchor]
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.activeBannerGrad && !self.activeSimBanner.hidden) {
        self.activeBannerGrad.frame = self.activeSimBanner.bounds;
    }
}

- (UIButton *)createTopIconButtonWithSymbol:(NSString *)symbolName action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setImage:[self symbolImageNamed:symbolName pointSize:14.0 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    btn.tintColor = [GeminiTheme textPrimaryColor];
    btn.backgroundColor = [GeminiTheme innerSurfaceColor];
    btn.layer.cornerRadius = 17.0;
    btn.layer.cornerCurve = kCACornerCurveContinuous;
    [btn.widthAnchor constraintEqualToConstant:34.0].active = YES;
    [btn.heightAnchor constraintEqualToConstant:34.0].active = YES;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];
    return btn;
}

#pragma mark - 3. 实时坐标极简毛玻璃 HUD（支持点击复制）

- (void)setupLiveHudCard {
    self.hudCardView = [[GeminiGlassView alloc] initWithCornerRadius:15.0 elevated:YES];
    [self.view addSubview:self.hudCardView];

    UITapGestureRecognizer *copyTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(copyCenterCoordinateAction)];
    [self.hudCardView addGestureRecognizer:copyTap];

    self.hudStatusDot = [[UIView alloc] init];
    self.hudStatusDot.translatesAutoresizingMaskIntoConstraints = NO;
    self.hudStatusDot.layer.cornerRadius = 3.5;
    self.hudStatusDot.backgroundColor = [UIColor systemGrayColor];
    [self.hudCardView.contentView addSubview:self.hudStatusDot];

    self.liveHudLabel = [[UILabel alloc] init];
    self.liveHudLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.liveHudLabel.font = [UIFont monospacedDigitSystemFontOfSize:10.5 weight:UIFontWeightMedium];
    self.liveHudLabel.textColor = [GeminiTheme textPrimaryColor];
    self.liveHudLabel.numberOfLines = 2;
    self.liveHudLabel.text = @"中心 读取中...\nGPS  等待定位";
    [self.hudCardView.contentView addSubview:self.liveHudLabel];

    [NSLayoutConstraint activateConstraints:@[
        [self.hudCardView.topAnchor constraintEqualToAnchor:self.topSearchPill.bottomAnchor constant:8.0],
        [self.hudCardView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12.0],
        [self.hudCardView.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-68.0],

        [self.hudStatusDot.leadingAnchor constraintEqualToAnchor:self.hudCardView.contentView.leadingAnchor constant:11.0],
        [self.hudStatusDot.centerYAnchor constraintEqualToAnchor:self.hudCardView.contentView.centerYAnchor],
        [self.hudStatusDot.widthAnchor constraintEqualToConstant:7.0],
        [self.hudStatusDot.heightAnchor constraintEqualToConstant:7.0],

        [self.liveHudLabel.topAnchor constraintEqualToAnchor:self.hudCardView.contentView.topAnchor constant:7.0],
        [self.liveHudLabel.bottomAnchor constraintEqualToAnchor:self.hudCardView.contentView.bottomAnchor constant:-7.0],
        [self.liveHudLabel.leadingAnchor constraintEqualToAnchor:self.hudStatusDot.trailingAnchor constant:8.0],
        [self.liveHudLabel.trailingAnchor constraintEqualToAnchor:self.hudCardView.contentView.trailingAnchor constant:-12.0]
    ]];
}

- (void)copyCenterCoordinateAction {
    [self triggerLightHaptic];
    CLLocationCoordinate2D c = self.mapView.centerCoordinate;
    NSString *str = [NSString stringWithFormat:@"%.6f, %.6f", c.latitude, c.longitude];
    [UIPasteboard generalPasteboard].string = str;
    [self showBannerWithText:[NSString stringWithFormat:@"已复制中心坐标 %@", str] accentColor:[GeminiTheme accentBlue]];
}

- (void)updateLiveHudForce:(BOOL)force {
    CFTimeInterval now = CACurrentMediaTime();
    if (!force && (now - self.lastHudUpdateTime) < 0.065) {
        return;
    }
    self.lastHudUpdateTime = now;

    CLLocationCoordinate2D center = self.mapView.centerCoordinate;
    NSString *gpsStr = self.hasLiveGPSCoord
        ? [NSString stringWithFormat:@"%.6f, %.6f", self.lastLiveGPSCoord.latitude, self.lastLiveGPSCoord.longitude]
        : @"等待定位";
    self.liveHudLabel.text = [NSString stringWithFormat:@"中心 %.6f, %.6f\nGPS  %@",
                              center.latitude, center.longitude, gpsStr];
}

#pragma mark - 4. 右侧折叠式极简毛玻璃工具胶囊

- (void)setupRightFloatingDock {
    self.rightDockView = [[GeminiGlassView alloc] initWithCornerRadius:22.0 elevated:YES];
    [self.view addSubview:self.rightDockView];

    UIStackView *outerStack = [[UIStackView alloc] init];
    outerStack.translatesAutoresizingMaskIntoConstraints = NO;
    outerStack.axis = UILayoutConstraintAxisVertical;
    outerStack.spacing = 0.0;
    [self.rightDockView.contentView addSubview:outerStack];

    self.dockToggleBtn = [self createDockIconButtonWithSymbol:@"slider.horizontal.3" tint:[GeminiTheme accentBlue] action:@selector(toggleRightDockAction)];
    [outerStack addArrangedSubview:self.dockToggleBtn];

    self.dockMenuStack = [[UIStackView alloc] init];
    self.dockMenuStack.axis = UILayoutConstraintAxisVertical;
    self.dockMenuStack.spacing = 0.0;
    self.dockMenuStack.hidden = YES;
    self.dockMenuStack.alpha = 0.0;

    UIView *div0 = [self createDockDivider];
    self.mapTypeBtn = [self createDockIconButtonWithSymbol:@"map.fill" tint:[GeminiTheme textPrimaryColor] action:@selector(dockMapStyleTapped)];
    UIView *div1 = [self createDockDivider];
    NSString *chSym = self.crosshairVisible ? @"plus.viewfinder" : @"viewfinder";
    self.crosshairDockBtn = [self createDockIconButtonWithSymbol:chSym tint:[GeminiTheme textPrimaryColor] action:@selector(dockCrosshairTapped)];
    UIView *div2 = [self createDockDivider];
    UIButton *pickCenterBtn = [self createDockIconButtonWithSymbol:@"scope" tint:[GeminiTheme accentIndigo] action:@selector(dockPickCenterTapped)];
    UIView *div3 = [self createDockDivider];
    UIButton *locateBtn = [self createDockIconButtonWithSymbol:@"location.fill" tint:[GeminiTheme accentBlue] action:@selector(dockLocateTapped)];

    [self.dockMenuStack addArrangedSubview:div0];
    [self.dockMenuStack addArrangedSubview:self.mapTypeBtn];
    [self.dockMenuStack addArrangedSubview:div1];
    [self.dockMenuStack addArrangedSubview:self.crosshairDockBtn];
    [self.dockMenuStack addArrangedSubview:div2];
    [self.dockMenuStack addArrangedSubview:pickCenterBtn];
    [self.dockMenuStack addArrangedSubview:div3];
    [self.dockMenuStack addArrangedSubview:locateBtn];
    [outerStack addArrangedSubview:self.dockMenuStack];

    [NSLayoutConstraint activateConstraints:@[
        [self.rightDockView.topAnchor constraintEqualToAnchor:self.topSearchPill.bottomAnchor constant:8.0],
        [self.rightDockView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12.0],
        [self.rightDockView.widthAnchor constraintEqualToConstant:44.0],

        [outerStack.topAnchor constraintEqualToAnchor:self.rightDockView.contentView.topAnchor constant:2.0],
        [outerStack.leadingAnchor constraintEqualToAnchor:self.rightDockView.contentView.leadingAnchor],
        [outerStack.trailingAnchor constraintEqualToAnchor:self.rightDockView.contentView.trailingAnchor],
        [outerStack.bottomAnchor constraintEqualToAnchor:self.rightDockView.contentView.bottomAnchor constant:-2.0]
    ]];
}

- (void)setRightDockExpanded:(BOOL)expanded animated:(BOOL)animated {
    self.dockExpanded = expanded;
    void (^updates)(void) = ^{
        self.dockMenuStack.hidden = !expanded;
        self.dockMenuStack.alpha = expanded ? 1.0 : 0.0;
        NSString *sym = expanded ? @"xmark" : @"slider.horizontal.3";
        [self.dockToggleBtn setImage:[self symbolImageNamed:sym pointSize:16.0 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
        [self.rightDockView layoutIfNeeded];
    };
    if (animated) {
        [UIView animateWithDuration:0.34
                              delay:0.0
             usingSpringWithDamping:0.82
              initialSpringVelocity:0.38
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:updates
                         completion:nil];
    } else {
        updates();
    }
}

- (void)toggleRightDockAction {
    [self triggerLightHaptic];
    [self setRightDockExpanded:!self.dockExpanded animated:YES];
}

- (void)dockMapStyleTapped {
    [self setRightDockExpanded:NO animated:YES];
    [self showMapStylePickerAction];
}

- (void)dockCrosshairTapped {
    [self setRightDockExpanded:NO animated:YES];
    [self showCrosshairMenuAction];
}

- (void)dockPickCenterTapped {
    [self triggerLightHaptic];
    [self setRightDockExpanded:NO animated:YES];
    [self pickCrosshairCenterAction];
}

- (void)dockLocateTapped {
    [self triggerLightHaptic];
    [self setRightDockExpanded:NO animated:YES];
    [self centerOnUserLocationAction];
}

- (UIButton *)createDockIconButtonWithSymbol:(NSString *)symbolName tint:(UIColor *)tint action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    [btn setImage:[self symbolImageNamed:symbolName pointSize:16.0 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    btn.tintColor = tint;
    [btn.heightAnchor constraintEqualToConstant:40.0].active = YES;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];
    return btn;
}

- (UIView *)createDockDivider {
    UIView *wrap = [[UIView alloc] init];
    [wrap.heightAnchor constraintEqualToConstant:0.5].active = YES;
    UIView *line = [[UIView alloc] init];
    line.translatesAutoresizingMaskIntoConstraints = NO;
    line.backgroundColor = [[UIColor separatorColor] colorWithAlphaComponent:0.28];
    [wrap addSubview:line];
    [NSLayoutConstraint activateConstraints:@[
        [line.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:10.0],
        [line.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-10.0],
        [line.topAnchor constraintEqualToAnchor:wrap.topAnchor],
        [line.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor]
    ]];
    return wrap;
}

- (void)showMapStylePickerAction {
    FastTileMapStyle cur = self.mapView.mapStyle;
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"选择高清地图源";
    sheet.sheetSubtitle = @"国内直连 1:1 Retina 渲染，已启用 80MB 本地磁盘缓存";
    sheet.headerSymbol = @"map.fill";
    sheet.options = @[
        [GeminiSheetOption optionWithTitle:@"高德真 2x Retina 超清（默认）" subtitle:@"清晰道路与操场轮廓" symbolName:@"map.fill" accentColor:[GeminiTheme accentBlue] selected:(cur == FastTileMapStyleGaodeHD)],
        [GeminiSheetOption optionWithTitle:@"高德高清卫星 + 路网标注" subtitle:@"对准操场跑道首选" symbolName:@"globe.asia.australia.fill" accentColor:[GeminiTheme accentEmerald] selected:(cur == FastTileMapStyleGaodeSatellite)],
        [GeminiSheetOption optionWithTitle:@"腾讯高清标准" subtitle:@"字体精致、校园操场清晰" symbolName:@"map" accentColor:[GeminiTheme accentIndigo] selected:(cur == FastTileMapStyleTencentStandard)],
        [GeminiSheetOption optionWithTitle:@"腾讯淡雅极简" subtitle:@"浅色现代低饱和风格" symbolName:@"sparkles" accentColor:[GeminiTheme accentCyan] selected:(cur == FastTileMapStyleTencentMinimal)],
        [GeminiSheetOption optionWithTitle:@"腾讯深色暗夜" subtitle:@"夜间护眼暗黑图源" symbolName:@"moon.stars.fill" accentColor:[GeminiTheme accentViolet] selected:(cur == FastTileMapStyleTencentDark)]
    ];
    NSArray<NSNumber *> *styles = @[@(FastTileMapStyleGaodeHD), @(FastTileMapStyleGaodeSatellite), @(FastTileMapStyleTencentStandard), @(FastTileMapStyleTencentMinimal), @(FastTileMapStyleTencentDark)];
    NSArray<NSString *> *names = @[@"高德超清标准", @"高德高清卫星", @"腾讯高清标准", @"腾讯淡雅极简", @"腾讯深色暗夜"];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf || idx < 0 || idx >= (NSInteger)styles.count) return;
        FastTileMapStyle s = (FastTileMapStyle)[styles[(NSUInteger)idx] integerValue];
        weakSelf.mapView.mapStyle = s;
        [SimStorageManager sharedManager].mapStyle = s;
        [weakSelf showBannerWithText:[NSString stringWithFormat:@"已切换至 %@", names[(NSUInteger)idx]] accentColor:[GeminiTheme accentBlue]];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)showCrosshairMenuAction {
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"准心开关与样式";
    sheet.sheetSubtitle = @"浏览地图时可随时隐藏中心准心";
    sheet.headerSymbol = @"plus.viewfinder";
    sheet.options = @[
        [GeminiSheetOption optionWithTitle:(self.crosshairVisible ? @"隐藏中心准心" : @"显示中心准心") subtitle:@"一键切换可见性" symbolName:(self.crosshairVisible ? @"eye.slash" : @"eye") accentColor:[GeminiTheme accentCoral] selected:NO],
        [GeminiSheetOption optionWithTitle:@"极简十字准心（默认）" subtitle:@"中心镂空不遮挡目标点" symbolName:@"plus.viewfinder" accentColor:[GeminiTheme accentIndigo] selected:(self.crosshairVisible && self.crosshairStyle == CrosshairStyleCross)],
        [GeminiSheetOption optionWithTitle:@"双环瞄准准心" subtitle:@"柔和蓝环配中心红点" symbolName:@"scope" accentColor:[GeminiTheme accentBlue] selected:(self.crosshairVisible && self.crosshairStyle == CrosshairStyleRing)],
        [GeminiSheetOption optionWithTitle:@"精简中心圆点" subtitle:@"极小占用面积" symbolName:@"smallcircle.filled.circle" accentColor:[GeminiTheme accentViolet] selected:(self.crosshairVisible && self.crosshairStyle == CrosshairStyleDot)]
    ];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf) return;
        if (idx == 0) {
            weakSelf.crosshairVisible = !weakSelf.crosshairVisible;
        } else {
            weakSelf.crosshairVisible = YES;
            weakSelf.crosshairStyle = (CrosshairStyleType)(idx - 1);
            [SimStorageManager sharedManager].crosshairStyle = weakSelf.crosshairStyle;
        }
        [SimStorageManager sharedManager].crosshairVisible = weakSelf.crosshairVisible;
        NSString *chSym = weakSelf.crosshairVisible ? @"plus.viewfinder" : @"viewfinder";
        [weakSelf.crosshairDockBtn setImage:[weakSelf symbolImageNamed:chSym pointSize:16.0 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
        [weakSelf rebuildCrosshairAppearance];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)pickCrosshairCenterAction {
    CLLocationCoordinate2D center = self.mapView.centerCoordinate;
    if ([self isRouteMode]) {
        if (self.manualDrawEnabled) {
            [self addRouteWaypoint:center];
        } else {
            [self showBannerWithText:@"防误触已锁定：请在「导入 / 操场」开启手动画线" accentColor:[GeminiTheme accentCoral]];
        }
    } else {
        [self selectMapCoordinate:center centerMap:NO];
    }
}

#pragma mark - 5. 底部 Gemini 同心圆角悬浮毛玻璃控制卡

- (void)setupBottomGeminiSheet {
    SimStorageManager *store = [SimStorageManager sharedManager];

    self.panelView = [[GeminiGlassView alloc] initWithCornerRadius:28.0 elevated:YES];
    [self.view addSubview:self.panelView];

    UIStackView *rootStack = [[UIStackView alloc] init];
    rootStack.translatesAutoresizingMaskIntoConstraints = NO;
    rootStack.axis = UILayoutConstraintAxisVertical;
    rootStack.spacing = 8.0;
    [self.panelView.contentView addSubview:rootStack];

    // 顶部柔和拖拽指示条
    UIView *grabberWrap = [[UIView alloc] init];
    [grabberWrap.heightAnchor constraintEqualToConstant:6.0].active = YES;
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
    [rootStack addArrangedSubview:grabberWrap];

    // 状态头行（呼吸光点徽章 + 快捷菜单 + 旋转收起圆钮）
    UIStackView *topRow = [[UIStackView alloc] init];
    topRow.axis = UILayoutConstraintAxisHorizontal;
    topRow.alignment = UIStackViewAlignmentCenter;
    topRow.spacing = 8.0;

    self.statusBadge = [[GeminiSparkleBadge alloc] init];

    UIView *spacer = [[UIView alloc] init];
    [spacer setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];

    self.topRightActionBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.topRightActionBtn.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    [self.topRightActionBtn setTitleColor:[GeminiTheme accentBlue] forState:UIControlStateNormal];
    self.topRightActionBtn.tintColor = [GeminiTheme accentBlue];
    self.topRightActionBtn.backgroundColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.12];
    self.topRightActionBtn.layer.cornerRadius = 13.0;
    self.topRightActionBtn.layer.cornerCurve = kCACornerCurveContinuous;
    self.topRightActionBtn.contentEdgeInsets = UIEdgeInsetsMake(4, 10, 4, 10);
    self.topRightActionBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [self.topRightActionBtn.heightAnchor constraintEqualToConstant:26.0].active = YES;
    [self.topRightActionBtn addTarget:self action:@selector(topRightActionTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topRightActionBtn gemini_enableSpringTapFeedback];

    self.collapseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.collapseBtn setImage:[self symbolImageNamed:@"chevron.down" pointSize:12.5 weight:UIImageSymbolWeightBold] forState:UIControlStateNormal];
    self.collapseBtn.tintColor = [GeminiTheme textSecondaryColor];
    self.collapseBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    self.collapseBtn.layer.cornerRadius = 13.0;
    [self.collapseBtn.widthAnchor constraintEqualToConstant:26.0].active = YES;
    [self.collapseBtn.heightAnchor constraintEqualToConstant:26.0].active = YES;
    [self.collapseBtn addTarget:self action:@selector(togglePanelCollapseAction) forControlEvents:UIControlEventTouchUpInside];
    [self.collapseBtn gemini_enableSpringTapFeedback];

    [topRow addArrangedSubview:self.statusBadge];
    [topRow addArrangedSubview:spacer];
    [topRow addArrangedSubview:self.topRightActionBtn];
    [topRow addArrangedSubview:self.collapseBtn];
    [rootStack addArrangedSubview:topRow];

    // 可折叠主体容器
    self.panelBodyContainer = [[UIView alloc] init];
    [rootStack addArrangedSubview:self.panelBodyContainer];

    UIStackView *bodyStack = [[UIStackView alloc] init];
    bodyStack.translatesAutoresizingMaskIntoConstraints = NO;
    bodyStack.axis = UILayoutConstraintAxisVertical;
    bodyStack.spacing = 8.0;
    [self.panelBodyContainer addSubview:bodyStack];

    // 三模式悬浮分段胶囊（单点 | 摇杆 | 路线）
    self.modeSegment = [[GeminiSegmentedPill alloc] initWithTitles:@[@"单点", @"摇杆", @"路线"]
                                                       symbolNames:@[@"mappin.and.ellipse", @"gamecontroller.fill", @"figure.run"]];
    [self.modeSegment.heightAnchor constraintEqualToConstant:36.0].active = YES;
    [self.modeSegment addTarget:self action:@selector(modeChangedAction) forControlEvents:UIControlEventValueChanged];
    [bodyStack addArrangedSubview:self.modeSegment];

    // 内嵌地址、实时遥测与多圈总进度条卡片（Gemini 浅蓝灰柔和衬底 R=18pt）
    UIView *infoBox = [[UIView alloc] init];
    infoBox.backgroundColor = [GeminiTheme innerSurfaceColor];
    infoBox.layer.cornerRadius = 18.0;
    infoBox.layer.cornerCurve = kCACornerCurveContinuous;

    UIStackView *infoStack = [[UIStackView alloc] init];
    infoStack.translatesAutoresizingMaskIntoConstraints = NO;
    infoStack.axis = UILayoutConstraintAxisVertical;
    infoStack.spacing = 4.5;
    [infoBox addSubview:infoStack];

    self.addressLabel = [[UILabel alloc] init];
    self.addressLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
    self.addressLabel.numberOfLines = 2;
    self.addressLabel.textColor = [GeminiTheme textPrimaryColor];

    self.coordLabel = [[UILabel alloc] init];
    self.coordLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightRegular];
    self.coordLabel.numberOfLines = 2;
    self.coordLabel.textColor = [GeminiTheme textSecondaryColor];

    self.runProgressBar = [[GeminiProgressBar alloc] init];
    self.runProgressBar.hidden = YES;
    self.runProgressBar.gradientCGColors = [GeminiTheme runningGradientCGColors];
    [self.runProgressBar.heightAnchor constraintEqualToConstant:5.0].active = YES;

    [infoStack addArrangedSubview:self.addressLabel];
    [infoStack addArrangedSubview:self.coordLabel];
    [infoStack addArrangedSubview:self.runProgressBar];

    [NSLayoutConstraint activateConstraints:@[
        [infoStack.topAnchor constraintEqualToAnchor:infoBox.topAnchor constant:9.0],
        [infoStack.leadingAnchor constraintEqualToAnchor:infoBox.leadingAnchor constant:13.0],
        [infoStack.trailingAnchor constraintEqualToAnchor:infoBox.trailingAnchor constant:-13.0],
        [infoStack.bottomAnchor constraintEqualToAnchor:infoBox.bottomAnchor constant:-9.0]
    ]];
    [bodyStack addArrangedSubview:infoBox];

    // 路线专属控制区
    self.routeControlsStack = [[UIStackView alloc] init];
    self.routeControlsStack.axis = UILayoutConstraintAxisVertical;
    self.routeControlsStack.spacing = 7.0;

    self.speedSegment = [[GeminiSegmentedPill alloc] initWithTitles:@[@"步行", @"跑步", @"骑行", @"驾车"]
                                                        symbolNames:@[@"figure.walk", @"figure.run", @"bicycle", @"car.fill"]];
    [self.speedSegment setSelectedSegmentIndex:MIN(3, MAX(0, store.transportMode)) animated:NO];
    [self.speedSegment.heightAnchor constraintEqualToConstant:32.0].active = YES;
    [self.speedSegment addTarget:self action:@selector(speedModeChangedAction) forControlEvents:UIControlEventValueChanged];
    [self.routeControlsStack addArrangedSubview:self.speedSegment];

    // 无级速度滑块行
    UIStackView *sliderRow = [[UIStackView alloc] init];
    sliderRow.axis = UILayoutConstraintAxisHorizontal;
    sliderRow.alignment = UIStackViewAlignmentCenter;
    sliderRow.spacing = 10.0;

    self.speedValueLabel = [[UILabel alloc] init];
    self.speedValueLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.speedValueLabel.textColor = [GeminiTheme textPrimaryColor];
    [self.speedValueLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    self.speedSlider = [[UISlider alloc] init];
    self.speedSlider.minimumTrackTintColor = [GeminiTheme accentBlue];
    self.speedSlider.maximumTrackTintColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.22];
    [self.speedSlider addTarget:self action:@selector(speedSliderChangedAction:) forControlEvents:UIControlEventValueChanged];

    [sliderRow addArrangedSubview:self.speedValueLabel];
    [sliderRow addArrangedSubview:self.speedSlider];
    [self.routeControlsStack addArrangedSubview:sliderRow];

    // 跑者画像与步频可视化卡片
    UIView *cadenceCard = [[UIView alloc] init];
    cadenceCard.backgroundColor = [GeminiTheme innerSurfaceColor];
    cadenceCard.layer.cornerRadius = 15.0;
    cadenceCard.layer.cornerCurve = kCACornerCurveContinuous;

    UIStackView *cadenceVStack = [[UIStackView alloc] init];
    cadenceVStack.translatesAutoresizingMaskIntoConstraints = NO;
    cadenceVStack.axis = UILayoutConstraintAxisVertical;
    cadenceVStack.spacing = 5.5;
    [cadenceCard addSubview:cadenceVStack];

    UIStackView *cadenceTop = [[UIStackView alloc] init];
    cadenceTop.axis = UILayoutConstraintAxisHorizontal;
    cadenceTop.alignment = UIStackViewAlignmentCenter;
    cadenceTop.spacing = 6.0;

    NSString *initProfile = [RouteSimEngine displayNameForProfile:(RunnerProfileType)store.runnerProfile];
    self.profileSelectBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.profileSelectBtn setTitle:[NSString stringWithFormat:@"%@", initProfile] forState:UIControlStateNormal];
    [self.profileSelectBtn setImage:[self symbolImageNamed:@"person.fill" pointSize:10.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    self.profileSelectBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.profileSelectBtn.backgroundColor = [[GeminiTheme accentIndigo] colorWithAlphaComponent:0.14];
    [self.profileSelectBtn setTitleColor:[GeminiTheme accentIndigo] forState:UIControlStateNormal];
    self.profileSelectBtn.tintColor = [GeminiTheme accentIndigo];
    self.profileSelectBtn.layer.cornerRadius = 9.0;
    self.profileSelectBtn.layer.cornerCurve = kCACornerCurveContinuous;
    self.profileSelectBtn.contentEdgeInsets = UIEdgeInsetsMake(3.5, 8, 3.5, 8);
    self.profileSelectBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [self.profileSelectBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [self.profileSelectBtn addTarget:self action:@selector(showRunnerProfilePickerAction) forControlEvents:UIControlEventTouchUpInside];
    [self.profileSelectBtn gemini_enableSpringTapFeedback];

    self.cadenceStatsLabel = [[UILabel alloc] init];
    self.cadenceStatsLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightMedium];
    self.cadenceStatsLabel.textColor = [GeminiTheme textPrimaryColor];
    self.cadenceStatsLabel.textAlignment = NSTextAlignmentRight;
    self.cadenceStatsLabel.text = @"步频 0 步/分 · 0 步";

    [cadenceTop addArrangedSubview:self.profileSelectBtn];
    [cadenceTop addArrangedSubview:self.cadenceStatsLabel];
    [cadenceVStack addArrangedSubview:cadenceTop];

    self.cadenceProgressBar = [[GeminiProgressBar alloc] init];
    self.cadenceProgressBar.gradientCGColors = [GeminiTheme progressGradientCGColors];
    [self.cadenceProgressBar.heightAnchor constraintEqualToConstant:5.0].active = YES;
    [cadenceVStack addArrangedSubview:self.cadenceProgressBar];

    [NSLayoutConstraint activateConstraints:@[
        [cadenceVStack.topAnchor constraintEqualToAnchor:cadenceCard.topAnchor constant:7.5],
        [cadenceVStack.leadingAnchor constraintEqualToAnchor:cadenceCard.leadingAnchor constant:11.0],
        [cadenceVStack.trailingAnchor constraintEqualToAnchor:cadenceCard.trailingAnchor constant:-11.0],
        [cadenceVStack.bottomAnchor constraintEqualToAnchor:cadenceCard.bottomAnchor constant:-7.5]
    ]];
    [self.routeControlsStack addArrangedSubview:cadenceCard];

    // 第一排 4-pill：基础路线选项
    UIStackView *routePillRow = [[UIStackView alloc] init];
    routePillRow.axis = UILayoutConstraintAxisHorizontal;
    routePillRow.distribution = UIStackViewDistributionFillProportionally;
    routePillRow.spacing = 6.0;

    self.roadSnapBtn = [self createTogglePillButtonWithAction:@selector(toggleRoadSnapAction)];
    self.closedLoopBtn = [self createTogglePillButtonWithAction:@selector(toggleClosedLoopAction)];
    self.trafficStopBtn = [self createTogglePillButtonWithAction:@selector(toggleTrafficStopAction)];

    self.lapsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.lapsButton.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.lapsButton.backgroundColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.14];
    [self.lapsButton setTitleColor:[GeminiTheme accentBlue] forState:UIControlStateNormal];
    self.lapsButton.tintColor = [GeminiTheme accentBlue];
    self.lapsButton.layer.cornerRadius = 11.0;
    self.lapsButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.lapsButton.contentEdgeInsets = UIEdgeInsetsMake(5, 8, 5, 8);
    self.lapsButton.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [self.lapsButton setImage:[self symbolImageNamed:@"arrow.triangle.2.circlepath" pointSize:10.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    [self.lapsButton.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [self.lapsButton addTarget:self action:@selector(promptSetLapsAction) forControlEvents:UIControlEventTouchUpInside];
    [self.lapsButton gemini_enableSpringTapFeedback];
    [self updateLapsButtonTitle];

    [routePillRow addArrangedSubview:self.roadSnapBtn];
    [routePillRow addArrangedSubview:self.closedLoopBtn];
    [routePillRow addArrangedSubview:self.lapsButton];
    [routePillRow addArrangedSubview:self.trafficStopBtn];
    [self.routeControlsStack addArrangedSubview:routePillRow];

    // 第二排 3-pill：拟真多圈变异控制
    UIStackView *variationRow = [[UIStackView alloc] init];
    variationRow.axis = UILayoutConstraintAxisHorizontal;
    variationRow.distribution = UIStackViewDistributionFillEqually;
    variationRow.spacing = 6.0;

    self.organicVarBtn = [self createTogglePillButtonWithAction:@selector(toggleOrganicVariationAction)];
    self.randomStartBtn = [self createTogglePillButtonWithAction:@selector(toggleRandomStartAction)];

    self.driftWidthBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.driftWidthBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.driftWidthBtn.backgroundColor = [[GeminiTheme accentCoral] colorWithAlphaComponent:0.14];
    [self.driftWidthBtn setTitleColor:[GeminiTheme accentCoral] forState:UIControlStateNormal];
    self.driftWidthBtn.tintColor = [GeminiTheme accentCoral];
    self.driftWidthBtn.layer.cornerRadius = 11.0;
    self.driftWidthBtn.layer.cornerCurve = kCACornerCurveContinuous;
    self.driftWidthBtn.contentEdgeInsets = UIEdgeInsetsMake(5, 6, 5, 6);
    self.driftWidthBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [self.driftWidthBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [self.driftWidthBtn addTarget:self action:@selector(showDriftWidthPickerAction) forControlEvents:UIControlEventTouchUpInside];
    [self.driftWidthBtn gemini_enableSpringTapFeedback];

    [variationRow addArrangedSubview:self.organicVarBtn];
    [variationRow addArrangedSubview:self.randomStartBtn];
    [variationRow addArrangedSubview:self.driftWidthBtn];
    [self.routeControlsStack addArrangedSubview:variationRow];

    [bodyStack addArrangedSubview:self.routeControlsStack];

    // 虚拟摇杆面板（摇杆模式显示）
    self.joystickView = [[JoystickOverlayView alloc] init];
    self.joystickView.delegate = self;
    self.joystickView.hidden = YES;
    [bodyStack addArrangedSubview:self.joystickView];

    // 单点扩展行：国内地图纠偏 + 高级参数（海拔/精度/微漂）
    self.gcjToggleBtn = [self createTogglePillButtonWithAction:@selector(toggleGCJAction)];
    self.gcjToggleBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;

    self.singleAdvancedBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.singleAdvancedBtn setTitle:@"高级参数 · 预设" forState:UIControlStateNormal];
    [self.singleAdvancedBtn setImage:[self symbolImageNamed:@"slider.horizontal.3" pointSize:11.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    [self.singleAdvancedBtn setTitleColor:[GeminiTheme accentIndigo] forState:UIControlStateNormal];
    self.singleAdvancedBtn.tintColor = [GeminiTheme accentIndigo];
    self.singleAdvancedBtn.titleLabel.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightSemibold];
    self.singleAdvancedBtn.backgroundColor = [[GeminiTheme accentIndigo] colorWithAlphaComponent:0.12];
    self.singleAdvancedBtn.layer.cornerRadius = 11.0;
    self.singleAdvancedBtn.layer.cornerCurve = kCACornerCurveContinuous;
    self.singleAdvancedBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -3, 0, 3);
    [self.singleAdvancedBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [self.singleAdvancedBtn addTarget:self action:@selector(showSinglePointConfigAction) forControlEvents:UIControlEventTouchUpInside];
    [self.singleAdvancedBtn gemini_enableSpringTapFeedback];

    self.singleAdvancedRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.gcjToggleBtn, self.singleAdvancedBtn]];
    self.singleAdvancedRow.axis = UILayoutConstraintAxisHorizontal;
    self.singleAdvancedRow.distribution = UIStackViewDistributionFillEqually;
    self.singleAdvancedRow.spacing = 8.0;
    [bodyStack addArrangedSubview:self.singleAdvancedRow];

    // 底部 Gemini 极光渐变主操作按钮 + 柔光还原按钮（同心 R=18pt）
    self.startButton = [[GeminiGradientButton alloc] initWithFrame:CGRectZero];
    self.startButton.titleLabel.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
    self.startButton.layer.cornerRadius = 18.0;
    [self.startButton addTarget:self action:@selector(startAction) forControlEvents:UIControlEventTouchUpInside];

    self.stopButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.stopButton setTitle:@"还原真实定位" forState:UIControlStateNormal];
    [self.stopButton setTitleColor:[GeminiTheme accentRose] forState:UIControlStateNormal];
    self.stopButton.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    self.stopButton.backgroundColor = [[GeminiTheme accentRose] colorWithAlphaComponent:0.12];
    self.stopButton.layer.cornerRadius = 18.0;
    self.stopButton.layer.cornerCurve = kCACornerCurveContinuous;
    self.stopButton.layer.borderWidth = 0.6;
    self.stopButton.layer.borderColor = [[GeminiTheme accentRose] colorWithAlphaComponent:0.22].CGColor;
    [self.stopButton addTarget:self action:@selector(stopAction) forControlEvents:UIControlEventTouchUpInside];
    [self.stopButton gemini_enableSpringTapFeedback];

    UIStackView *btnStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.startButton, self.stopButton]];
    btnStack.axis = UILayoutConstraintAxisHorizontal;
    btnStack.distribution = UIStackViewDistributionFillEqually;
    btnStack.spacing = 10.0;
    [btnStack.heightAnchor constraintEqualToConstant:47.0].active = YES;
    [bodyStack addArrangedSubview:btnStack];

    self.panelBottomConstraint = [self.panelView.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-6.0];
    UIPanGestureRecognizer *panelPan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanelDrag:)];
    panelPan.cancelsTouchesInView = NO;
    [self.panelView addGestureRecognizer:panelPan];

    [NSLayoutConstraint activateConstraints:@[
        [bodyStack.topAnchor constraintEqualToAnchor:self.panelBodyContainer.topAnchor],
        [bodyStack.leadingAnchor constraintEqualToAnchor:self.panelBodyContainer.leadingAnchor],
        [bodyStack.trailingAnchor constraintEqualToAnchor:self.panelBodyContainer.trailingAnchor],
        [bodyStack.bottomAnchor constraintEqualToAnchor:self.panelBodyContainer.bottomAnchor],

        [self.panelView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:10.0],
        [self.panelView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-10.0],
        self.panelBottomConstraint,

        [rootStack.topAnchor constraintEqualToAnchor:self.panelView.contentView.topAnchor constant:9.0],
        [rootStack.leadingAnchor constraintEqualToAnchor:self.panelView.contentView.leadingAnchor constant:13.0],
        [rootStack.trailingAnchor constraintEqualToAnchor:self.panelView.contentView.trailingAnchor constant:-13.0],
        [rootStack.bottomAnchor constraintEqualToAnchor:self.panelView.contentView.bottomAnchor constant:-13.0]
    ]];

    [self configureSliderForTransportMode:(RouteTransportMode)self.speedSegment.selectedSegmentIndex applyDefault:NO];
    self.speedSlider.value = fmax(self.speedSlider.minimumValue, fmin(self.speedSlider.maximumValue, (float)store.preferredSpeedKmh));
    [self applyCurrentSliderSpeed];
    [self refreshToggleButtons];
    [self updateStatusBadge];
}

- (void)setupBottomRightLocateButton {
    self.floatingLocateCard = [[GeminiGlassView alloc] initWithCornerRadius:22.0 elevated:YES];
    [self.view addSubview:self.floatingLocateCard];

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    [btn setImage:[self symbolImageNamed:@"location.fill" pointSize:17.0 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    btn.tintColor = [GeminiTheme accentBlue];
    [btn addTarget:self action:@selector(centerOnUserLocationAction) forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];
    [self.floatingLocateCard.contentView addSubview:btn];

    [NSLayoutConstraint activateConstraints:@[
        [self.floatingLocateCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12.0],
        [self.floatingLocateCard.bottomAnchor constraintEqualToAnchor:self.panelView.topAnchor constant:-10.0],
        [self.floatingLocateCard.widthAnchor constraintEqualToConstant:44.0],
        [self.floatingLocateCard.heightAnchor constraintEqualToConstant:44.0],

        [btn.topAnchor constraintEqualToAnchor:self.floatingLocateCard.contentView.topAnchor],
        [btn.leadingAnchor constraintEqualToAnchor:self.floatingLocateCard.contentView.leadingAnchor],
        [btn.trailingAnchor constraintEqualToAnchor:self.floatingLocateCard.contentView.trailingAnchor],
        [btn.bottomAnchor constraintEqualToAnchor:self.floatingLocateCard.contentView.bottomAnchor]
    ]];

    // 视角跟随跑者按钮（跑步模拟进行中自动显示）
    self.followRunnerCard = [[GeminiGlassView alloc] initWithCornerRadius:22.0 elevated:YES];
    self.followRunnerCard.hidden = YES;
    [self.view addSubview:self.followRunnerCard];

    self.followRunnerBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.followRunnerBtn.translatesAutoresizingMaskIntoConstraints = NO;
    [self.followRunnerBtn setImage:[self symbolImageNamed:@"location.north.line.fill" pointSize:16.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
    [self.followRunnerBtn addTarget:self action:@selector(toggleFollowRunnerAction) forControlEvents:UIControlEventTouchUpInside];
    [self.followRunnerBtn gemini_enableSpringTapFeedback];
    [self.followRunnerCard.contentView addSubview:self.followRunnerBtn];
    [self refreshFollowRunnerButtonStyle];

    [NSLayoutConstraint activateConstraints:@[
        [self.followRunnerCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12.0],
        [self.followRunnerCard.bottomAnchor constraintEqualToAnchor:self.floatingLocateCard.topAnchor constant:-8.0],
        [self.followRunnerCard.widthAnchor constraintEqualToConstant:44.0],
        [self.followRunnerCard.heightAnchor constraintEqualToConstant:44.0],

        [self.followRunnerBtn.topAnchor constraintEqualToAnchor:self.followRunnerCard.contentView.topAnchor],
        [self.followRunnerBtn.leadingAnchor constraintEqualToAnchor:self.followRunnerCard.contentView.leadingAnchor],
        [self.followRunnerBtn.trailingAnchor constraintEqualToAnchor:self.followRunnerCard.contentView.trailingAnchor],
        [self.followRunnerBtn.bottomAnchor constraintEqualToAnchor:self.followRunnerCard.contentView.bottomAnchor]
    ]];
}

- (void)refreshFollowRunnerButtonStyle {
    self.followRunnerBtn.tintColor = self.followRunnerEnabled ? [GeminiTheme accentIndigo] : [GeminiTheme textSecondaryColor];
}

- (void)toggleFollowRunnerAction {
    [self triggerSelectionHaptic];
    self.followRunnerEnabled = !self.followRunnerEnabled;
    [SimStorageManager sharedManager].followRunnerEnabled = self.followRunnerEnabled;
    [self refreshFollowRunnerButtonStyle];
    [self showBannerWithText:(self.followRunnerEnabled ? @"已开启视角跟随跑者" : @"已关闭视角跟随（可自由拖图）")
                 accentColor:(self.followRunnerEnabled ? [GeminiTheme accentIndigo] : [UIColor systemGrayColor])];
}

- (void)setPanelCollapsed:(BOOL)collapsed animated:(BOOL)animated {
    self.panelCollapsed = collapsed;
    self.panelBottomConstraint.constant = -6.0;
    void (^updates)(void) = ^{
        self.panelView.transform = CGAffineTransformIdentity;
        self.floatingLocateCard.transform = CGAffineTransformIdentity;
        self.followRunnerCard.transform = CGAffineTransformIdentity;
        self.panelBodyContainer.hidden = collapsed;
        self.panelBodyContainer.alpha = collapsed ? 0.0 : 1.0;
        self.collapseBtn.transform = collapsed ? CGAffineTransformMakeRotation((CGFloat)M_PI) : CGAffineTransformIdentity;
        [self.view layoutIfNeeded];
    };
    if (animated) {
        [UIView animateWithDuration:0.38
                              delay:0.0
             usingSpringWithDamping:0.86
              initialSpringVelocity:0.35
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:updates
                         completion:nil];
    } else {
        updates();
    }
}

- (void)togglePanelCollapseAction {
    [self triggerLightHaptic];
    [self setPanelCollapsed:!self.panelCollapsed animated:YES];
}

- (void)handlePanelDrag:(UIPanGestureRecognizer *)pan {
    CGPoint locInSlider = [pan locationInView:self.speedSlider];
    if (!self.panelCollapsed && !self.routeControlsStack.hidden && CGRectContainsPoint(CGRectInset(self.speedSlider.bounds, -14, -18), locInSlider)) {
        return;
    }

    CGPoint translation = [pan translationInView:self.view];
    CGPoint velocity = [pan velocityInView:self.view];

    if (pan.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = translation.y;
        if (!self.panelCollapsed) {
            CGFloat clamped = (dy > 0) ? dy : (dy * 0.14);
            self.panelView.transform = CGAffineTransformMakeTranslation(0, clamped);
            self.floatingLocateCard.transform = CGAffineTransformMakeTranslation(0, clamped);
            self.followRunnerCard.transform = CGAffineTransformMakeTranslation(0, clamped);
            self.panelBodyContainer.alpha = fmax(0.25, 1.0 - (fmax(0, dy) / 220.0));
        } else {
            CGFloat clamped = (dy < 0) ? fmax(-90.0, dy * 0.65) : (dy * 0.14);
            self.panelView.transform = CGAffineTransformMakeTranslation(0, clamped);
            self.floatingLocateCard.transform = CGAffineTransformMakeTranslation(0, clamped);
            self.followRunnerCard.transform = CGAffineTransformMakeTranslation(0, clamped);
        }
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (!self.panelCollapsed) {
            BOOL shouldCollapse = (translation.y > 48.0 || velocity.y > 360.0);
            [self setPanelCollapsed:shouldCollapse animated:YES];
        } else {
            BOOL shouldExpand = (translation.y < -30.0 || velocity.y < -280.0);
            [self setPanelCollapsed:!shouldExpand animated:YES];
        }
    }
}

- (void)setupLocationManager {
    self.locationManager = [[CLLocationManager alloc] init];
    self.locationManager.delegate = self;
    self.locationManager.desiredAccuracy = kCLLocationAccuracyBest;
    self.locationManager.allowsBackgroundLocationUpdates = YES;
    self.locationManager.pausesLocationUpdatesAutomatically = NO;
    [self.locationManager requestWhenInUseAuthorization];
    [self.locationManager requestAlwaysAuthorization];
    [self.locationManager startUpdatingLocation];
    if ([CLLocationManager headingAvailable]) {
        self.locationManager.headingFilter = 2.0;
        [self.locationManager startUpdatingHeading];
    }
}

#pragma mark - 开关切换事件（自动持久化）

- (void)toggleRoadSnapAction {
    [self triggerSelectionHaptic];
    self.roadSnapEnabled = !self.roadSnapEnabled;
    [self refreshToggleButtons];
    [self rebuildRoutePolyline];
}

- (void)toggleClosedLoopAction {
    [self triggerSelectionHaptic];
    self.closedLoopEnabled = !self.closedLoopEnabled;
    [RouteSimEngine sharedEngine].closedLoopEnabled = self.closedLoopEnabled;
    [SimStorageManager sharedManager].closedLoopEnabled = self.closedLoopEnabled;
    [self refreshToggleButtons];
    [self updateRouteSummaryText];
}

- (void)toggleTrafficStopAction {
    [self triggerSelectionHaptic];
    self.trafficStopEnabled = !self.trafficStopEnabled;
    [RouteSimEngine sharedEngine].trafficStopEnabled = self.trafficStopEnabled;
    [SimStorageManager sharedManager].trafficStopEnabled = self.trafficStopEnabled;
    [self refreshToggleButtons];
}

- (void)toggleOrganicVariationAction {
    [self triggerSelectionHaptic];
    self.organicVariationEnabled = !self.organicVariationEnabled;
    [RouteSimEngine sharedEngine].organicVariationEnabled = self.organicVariationEnabled;
    [SimStorageManager sharedManager].organicVariationEnabled = self.organicVariationEnabled;
    [self refreshToggleButtons];
    [self showBannerWithText:(self.organicVariationEnabled ? @"已开启多圈平滑变道与配速起伏" : @"已关闭拟真变道（按基准线匀速）")
                 accentColor:(self.organicVariationEnabled ? [GeminiTheme accentCoral] : [UIColor systemGrayColor])];
}

- (void)toggleRandomStartAction {
    [self triggerSelectionHaptic];
    self.randomizeStartPointEnabled = !self.randomizeStartPointEnabled;
    [RouteSimEngine sharedEngine].randomizeStartPointEnabled = self.randomizeStartPointEnabled;
    [SimStorageManager sharedManager].randomizeStartPointEnabled = self.randomizeStartPointEnabled;
    [self refreshToggleButtons];
    [self showBannerWithText:(self.randomizeStartPointEnabled ? @"每次开跑将随机选择起跑点" : @"每次开跑固定从轨迹第 1 点出发")
                 accentColor:(self.randomizeStartPointEnabled ? [GeminiTheme accentIndigo] : [UIColor systemGrayColor])];
}

- (void)showDriftWidthPickerAction {
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"每圈横向变道幅度";
    sheet.sheetSubtitle = @"标准跑道每道宽 1.22m，推荐 ±2.4m（约 2~3 道自然切换）";
    sheet.headerSymbol = @"waveform.path";
    NSArray<NSNumber *> *presets = @[@1.2, @1.8, @2.4, @3.2, @4.2];
    NSArray<NSString *> *titles = @[@"±1.2m · 轻微贴道", @"±1.8m · 稳健慢跑", @"±2.4m · 推荐标准", @"±3.2m · 宽松操场", @"±4.2m · 极宽错开"];
    NSArray<NSString *> *subs = @[@"约 1 条跑道内微漂", @"约 1~2 道平滑切换", @"约 2~3 道自然变道", @"约 3~4 道大幅错开", @"50 圈完全不重叠"];
    NSMutableArray<GeminiSheetOption *> *opts = [NSMutableArray array];
    for (NSUInteger i = 0; i < presets.count; i++) {
        BOOL sel = (fabs(self.maxLateralDriftMeters - presets[i].doubleValue) < 0.05);
        [opts addObject:[GeminiSheetOption optionWithTitle:titles[i] subtitle:subs[i] symbolName:@"arrow.left.and.right" accentColor:[GeminiTheme accentCoral] selected:sel]];
    }
    sheet.options = opts;
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf || idx < 0 || idx >= (NSInteger)presets.count) return;
        double val = presets[(NSUInteger)idx].doubleValue;
        weakSelf.maxLateralDriftMeters = val;
        weakSelf.organicVariationEnabled = YES;
        [RouteSimEngine sharedEngine].maxLateralDriftMeters = val;
        [RouteSimEngine sharedEngine].organicVariationEnabled = YES;
        [SimStorageManager sharedManager].maxLateralDriftMeters = val;
        [SimStorageManager sharedManager].organicVariationEnabled = YES;
        [weakSelf refreshToggleButtons];
        [weakSelf showBannerWithText:[NSString stringWithFormat:@"变道偏移已设为 ±%.1f 米", val] accentColor:[GeminiTheme accentCoral]];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)toggleGCJAction {
    [self triggerSelectionHaptic];
    self.gcjConvertEnabled = !self.gcjConvertEnabled;
    [RouteSimEngine sharedEngine].convertGCJ02ToWGS84 = self.gcjConvertEnabled;
    [SimStorageManager sharedManager].gcjConvertEnabled = self.gcjConvertEnabled;
    [self refreshToggleButtons];
    [self updateCoordinateDisplay];
}

#pragma mark - 模式与菜单

- (void)modeChangedAction {
    [self triggerSelectionHaptic];
    if (self.panelCollapsed) {
        [self setPanelCollapsed:NO animated:YES];
    }
    if ([self isRouteMode] && self.plannedRouteCoords.count == 0) {
        NSDictionary *latest = [[SimStorageManager sharedManager] loadSavedRoutes].firstObject;
        if (latest) {
            NSArray *packed = latest[@"coords"];
            NSMutableArray<NSValue *> *coords = [NSMutableArray arrayWithCapacity:packed.count];
            for (NSArray *pair in packed) {
                if (pair.count >= 2) {
                    [coords addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake([pair[0] doubleValue], [pair[1] doubleValue])]];
                }
            }
            if (coords.count >= 2) {
                [self loadImportedOrGeneratedRoute:coords
                                             label:[NSString stringWithFormat:@"已自动恢复：%@", latest[@"name"] ?: @"上次轨迹"]];
            }
        }
    }
    [self refreshUIForCurrentModeAnimated:YES];
}

- (void)updateLapsButtonTitle {
    NSString *title = (self.configuredLaps == 0) ? @"无限圈" : [NSString stringWithFormat:@"%ld 圈", (long)self.configuredLaps];
    [self.lapsButton setTitle:title forState:UIControlStateNormal];
}

- (void)refreshUIForCurrentMode {
    [self refreshUIForCurrentModeAnimated:YES];
}

- (void)refreshUIForCurrentModeAnimated:(BOOL)animated {
    BOOL routeMode = [self isRouteMode];
    BOOL joystickMode = [self isJoystickMode];
    BOOL singleMode = (!routeMode && !joystickMode);
    BOOL running = [RouteSimEngine sharedEngine].isRunning;

    void (^updates)(void) = ^{
        self.routeControlsStack.hidden = !routeMode;
        self.routeControlsStack.alpha = routeMode ? 1.0 : 0.0;
        self.joystickView.hidden = !joystickMode;
        self.joystickView.alpha = joystickMode ? 1.0 : 0.0;
        self.singleAdvancedBtn.hidden = !singleMode;
        self.runProgressBar.hidden = !(routeMode && running);
        self.followRunnerCard.hidden = !running;
        if (routeMode) {
            [self.mapView setSelectedPinCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
            [self.topRightActionBtn setTitle:@"导入 / 操场" forState:UIControlStateNormal];
            [self.topRightActionBtn setImage:[self symbolImageNamed:@"tray.and.arrow.down.fill" pointSize:11.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
            if (running) {
                [self.startButton setTitle:([RouteSimEngine sharedEngine].isPaused ? @"继续移动" : @"暂停移动") forState:UIControlStateNormal];
                [self.startButton setGradientCGColors:[GeminiTheme runningGradientCGColors] animated:animated];
            } else {
                [self.startButton setTitle:@"开始路线模拟" forState:UIControlStateNormal];
                [self.startButton setGradientCGColors:[GeminiTheme primaryGradientCGColors] animated:animated];
            }
            [self updateRouteSummaryText];
        } else if (joystickMode) {
            if (!running) {
                [self.mapView setMovingRunnerCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
            }
            [self.topRightActionBtn setTitle:@"收藏此点" forState:UIControlStateNormal];
            [self.topRightActionBtn setImage:[self symbolImageNamed:@"star.fill" pointSize:11.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
            [self.startButton setTitle:([LocationSimEngine sharedEngine].isSimulating ? @"重置摇杆起点" : @"锁定中心为起点") forState:UIControlStateNormal];
            [self.startButton setGradientCGColors:[GeminiTheme primaryGradientCGColors] animated:animated];
            [self updateCoordinateDisplay];
        } else {
            if (!running) {
                [self.mapView setMovingRunnerCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
            }
            [self.mapView setSelectedPinCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
            [self.topRightActionBtn setTitle:@"收藏此点" forState:UIControlStateNormal];
            [self.topRightActionBtn setImage:[self symbolImageNamed:@"star.fill" pointSize:11.5 weight:UIImageSymbolWeightSemibold] forState:UIControlStateNormal];
            [self.startButton setTitle:@"锁定此位置" forState:UIControlStateNormal];
            [self.startButton setGradientCGColors:[GeminiTheme primaryGradientCGColors] animated:animated];
            [self updateCoordinateDisplay];
        }
        [self updateStatusBadge];
        [self.view layoutIfNeeded];
    };

    if (animated) {
        [UIView animateWithDuration:0.34
                              delay:0.0
             usingSpringWithDamping:0.86
              initialSpringVelocity:0.28
                            options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionAllowUserInteraction
                         animations:updates
                         completion:nil];
    } else {
        updates();
    }
}

- (void)topRightActionTapped {
    if ([self isRouteMode]) {
        [self showRouteToolsMenu];
    } else {
        [self saveCurrentFavoriteAction];
    }
}

- (void)showRouteToolsMenu {
    [self triggerLightHaptic];
    GeminiRouteToolsSheetViewController *sheet = [[GeminiRouteToolsSheetViewController alloc] init];
    sheet.hasRoute = (self.plannedRouteCoords.count >= 2);
    sheet.manualDrawEnabled = self.manualDrawEnabled;
    sheet.waypointCount = self.waypoints.count;
    sheet.savedRouteCount = [[SimStorageManager sharedManager] loadSavedRoutes].count;
    sheet.backgroundKeepAliveEnabled = self.backgroundKeepAliveEnabled;

    __weak typeof(self) weakSelf = self;
    sheet.onSelectAction = ^(GeminiRouteToolAction action) {
        if (!weakSelf) return;
        switch (action) {
            case GeminiRouteToolActionSmartGenerate:
                [weakSelf showSmartRoutePromptAction];
                break;
            case GeminiRouteToolActionTrack400m:
                [weakSelf promptGenerateTrackAction];
                break;
            case GeminiRouteToolActionImportGPX:
                [weakSelf showUnifiedGPXImportMenu];
                break;
            case GeminiRouteToolActionSavedLibrary:
                [weakSelf showSavedRoutesLibraryAction];
                break;
            case GeminiRouteToolActionPrelockStart:
                [weakSelf prelockToRouteStartAction];
                break;
            case GeminiRouteToolActionToggleManualDraw:
                weakSelf.manualDrawEnabled = !weakSelf.manualDrawEnabled;
                [weakSelf updateRouteSummaryText];
                [weakSelf showBannerWithText:(weakSelf.manualDrawEnabled ? @"已开启手动画线：点击地图添加路径点" : @"已关闭手动画线（防误触）")
                                 accentColor:(weakSelf.manualDrawEnabled ? [GeminiTheme accentEmerald] : [UIColor systemGrayColor])];
                break;
            case GeminiRouteToolActionUndoWaypoint:
                if (weakSelf.waypoints.count > 0) {
                    [weakSelf.waypoints removeLastObject];
                    [weakSelf.mapView setWaypointCoordinates:weakSelf.waypoints];
                    [weakSelf rebuildRoutePolyline];
                }
                break;
            case GeminiRouteToolActionClearRoute:
                weakSelf.manualDrawEnabled = NO;
                [weakSelf clearRouteWaypoints];
                break;
            case GeminiRouteToolActionExportGPX:
                [weakSelf exportCurrentRouteAsGPX];
                break;
            case GeminiRouteToolActionToggleKeepAlive:
                weakSelf.backgroundKeepAliveEnabled = !weakSelf.backgroundKeepAliveEnabled;
                [RouteSimEngine sharedEngine].backgroundKeepAliveEnabled = weakSelf.backgroundKeepAliveEnabled;
                [SimStorageManager sharedManager].backgroundKeepAliveEnabled = weakSelf.backgroundKeepAliveEnabled;
                [weakSelf showBannerWithText:(weakSelf.backgroundKeepAliveEnabled ? @"已开启后台静音防休眠（锁屏长跑更稳）" : @"已关闭后台静音防休眠")
                                 accentColor:(weakSelf.backgroundKeepAliveEnabled ? [GeminiTheme accentEmerald] : [UIColor systemGrayColor])];
                break;
        }
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)showUnifiedGPXImportMenu {
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"导入 GPX / CSV 轨迹";
    sheet.sheetSubtitle = @"选择文件来源与原始坐标系";
    sheet.headerSymbol = @"doc.badge.plus";
    sheet.options = @[
        [GeminiSheetOption optionWithTitle:@"本机目录 /tmp 直接读取（推荐）" subtitle:@"免选择器秒导入，支持 Filza / scp" symbolName:@"folder.badge.plus" accentColor:[GeminiTheme accentBlue] selected:NO],
        [GeminiSheetOption optionWithTitle:@"系统文件导入（标准 WGS-84）" subtitle:@"佳明 / Apple 健身 / 两步路通用" symbolName:@"doc.text" accentColor:[GeminiTheme accentIndigo] selected:NO],
        [GeminiSheetOption optionWithTitle:@"系统文件导入（国内 GCJ-02）" subtitle:@"高德 / 腾讯直接导出的火星坐标" symbolName:@"globe.asia.australia.fill" accentColor:[GeminiTheme accentEmerald] selected:NO]
    ];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf) return;
        if (idx == 0) {
            weakSelf.pendingImportSourceIsWGS84 = YES;
            [weakSelf showLocalDirectoryGPXPicker];
        } else if (idx == 1) {
            weakSelf.pendingImportSourceIsWGS84 = YES;
            [weakSelf openDocumentPicker];
        } else if (idx == 2) {
            weakSelf.pendingImportSourceIsWGS84 = NO;
            [weakSelf openDocumentPicker];
        }
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)showSmartRoutePromptAction {
    GeminiSmartRoutePromptViewController *promptVC = [[GeminiSmartRoutePromptViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    promptVC.onSubmitPrompt = ^(NSString *prompt) {
        [weakSelf runSmartRouteGenerationWithPrompt:prompt];
    };
    [self presentViewController:promptVC animated:NO completion:nil];
}

- (void)runSmartRouteGenerationWithPrompt:(NSString *)prompt {
    [self showBannerWithText:@"正在根据描述智能规划路线..." accentColor:[GeminiTheme accentIndigo]];
    self.addressLabel.text = [NSString stringWithFormat:@"正在生成：%@", prompt];
    self.coordLabel.text = @"优先匹配附近真实道路，请稍候...";

    CLLocationCoordinate2D center = self.mapView.centerCoordinate;
    MKCoordinateRegion region = [self.mapView currentMKRegion];
    double defaultMPS = fmax(1.2, self.speedSlider.value / 3.6);

    __weak typeof(self) weakSelf = self;
    [SmartRouteGenerator generateRouteFromPrompt:prompt
                                          center:center
                                    searchRegion:region
                                 defaultSpeedMPS:defaultMPS
                                      completion:^(SmartRouteResult * _Nullable result, NSError * _Nullable error) {
        if (!weakSelf) return;
        if (!result || result.coordinates.count < 2) {
            [weakSelf showToastWithTitle:@"未能生成路线" message:error.localizedDescription ?: @"请尝试输入如「3公里 沿路环线」或「操场跑 5km」"];
            [weakSelf updateRouteSummaryText];
            return;
        }
        if (result.hasSuggestedTransportMode) {
            [weakSelf.speedSegment setSelectedSegmentIndex:result.suggestedTransportMode animated:YES];
            [RouteSimEngine sharedEngine].transportMode = result.suggestedTransportMode;
            [SimStorageManager sharedManager].transportMode = result.suggestedTransportMode;
            [weakSelf configureSliderForTransportMode:result.suggestedTransportMode applyDefault:NO];
        }
        weakSelf.closedLoopEnabled = result.closedLoop;
        [RouteSimEngine sharedEngine].closedLoopEnabled = result.closedLoop;
        [SimStorageManager sharedManager].closedLoopEnabled = result.closedLoop;

        if (result.suggestedLaps > 0) {
            weakSelf.configuredLaps = result.suggestedLaps;
            [RouteSimEngine sharedEngine].targetLaps = result.suggestedLaps;
            [SimStorageManager sharedManager].configuredLaps = result.suggestedLaps;
            [weakSelf updateLapsButtonTitle];
        }
        weakSelf.roadSnapEnabled = NO;
        [weakSelf refreshToggleButtons];

        [[SimStorageManager sharedManager] saveRouteWithName:result.title coords:result.coordinates];
        [weakSelf loadImportedOrGeneratedRoute:result.coordinates label:result.title];
        weakSelf.coordLabel.text = result.subtitle;
        [weakSelf triggerMediumHaptic];
        [weakSelf showBannerWithText:[NSString stringWithFormat:@"已生成：%@", result.title] accentColor:[GeminiTheme accentEmerald]];
    }];
}

- (void)prelockToRouteStartAction {
    if (self.plannedRouteCoords.count < 2) return;
    RouteSimEngine *engine = [RouteSimEngine sharedEngine];
    [engine stopAndKeepLocation:YES];
    engine.closedLoopEnabled = self.closedLoopEnabled;
    engine.organicVariationEnabled = self.organicVariationEnabled;
    engine.randomizeStartPointEnabled = self.randomizeStartPointEnabled;
    engine.maxLateralDriftMeters = self.maxLateralDriftMeters;

    CLLocationCoordinate2D startMap = [engine prepareNextStartCoordinateForRoute:self.plannedRouteCoords];
    if (!CLLocationCoordinate2DIsValid(startMap)) {
        startMap = [self.plannedRouteCoords.firstObject MKCoordinateValue];
    }
    CLLocationCoordinate2D startWGS = self.gcjConvertEnabled ? [CoordTransform gcj02ToWgs84:startMap] : startMap;
    NSError *err = nil;
    BOOL ok = [[LocationSimEngine sharedEngine] startSimulationWithWGS84Coordinate:startWGS altitude:15.0 error:&err];
    [self.mapView setCenterCoordinate:startMap zoomLevel:17.2 animated:YES];
    [self.mapView setMovingRunnerCoordinate:startMap valid:YES];
    [self.mapView setActualTrailCoordinates:nil];
    [self updateStatusBadge];
    if (ok) {
        [self triggerMediumHaptic];
        NSString *msg = self.randomizeStartPointEnabled
            ? @"已锁定本次随机起跑点，切去运动 App 开跑后再点「开始路线模拟」"
            : @"已锁定轨迹起跑点，开跑时将无缝衔接";
        [self showBannerWithText:msg accentColor:[GeminiTheme accentEmerald]];
    } else {
        [self showToastWithTitle:@"预定位失败" message:err.localizedDescription ?: @"未知错误"];
    }
}

- (void)openDocumentPicker {
    NSArray<NSString *> *types = @[@"public.item", @"public.content", @"public.data", @"public.xml", @"public.plain-text", @"com.topografix.gpx"];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:types inMode:UIDocumentPickerModeOpen];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)showLocalDirectoryGPXPicker {
    NSMutableArray<NSURL *> *foundFiles = [NSMutableArray array];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray<NSString *> *dirs = @[
        @"/tmp",
        @"/var/mobile/Documents",
        @"/var/mobile/Downloads",
        [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: @"/tmp" copy]
    ];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *dir in dirs) {
        NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:nil];
        for (NSString *name in items) {
            NSString *ext = name.pathExtension.lowercaseString;
            if ([ext isEqualToString:@"gpx"] || [ext isEqualToString:@"csv"] || [ext isEqualToString:@"txt"]) {
                NSString *full = [dir stringByAppendingPathComponent:name];
                if (![seen containsObject:full]) {
                    [seen addObject:full];
                    [foundFiles addObject:[NSURL fileURLWithPath:full]];
                }
            }
        }
    }

    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"从本机目录读取 GPX";
    sheet.sheetSubtitle = @"把 .gpx 放进 /tmp 即可秒导入，或点最下方手动输入路径";
    sheet.headerSymbol = @"folder.fill";

    NSMutableArray<GeminiSheetOption *> *opts = [NSMutableArray array];
    for (NSURL *fileURL in foundFiles) {
        [opts addObject:[GeminiSheetOption optionWithTitle:fileURL.lastPathComponent
                                                  subtitle:fileURL.URLByDeletingLastPathComponent.path
                                                symbolName:@"doc.fill"
                                               accentColor:[GeminiTheme accentBlue]
                                                  selected:NO]];
    }
    [opts addObject:[GeminiSheetOption optionWithTitle:@"手动输入 .gpx 文件路径"
                                              subtitle:@"可从 Filza 复制完整路径粘贴"
                                            symbolName:@"keyboard"
                                           accentColor:[GeminiTheme accentIndigo]
                                              selected:NO]];
    sheet.options = opts;
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf) return;
        if (idx >= 0 && (NSUInteger)idx < foundFiles.count) {
            [weakSelf importRouteFromURLAsync:foundFiles[(NSUInteger)idx]];
        } else {
            [weakSelf promptManualFilePathImport];
        }
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)promptManualFilePathImport {
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = @"输入轨迹文件路径";
    modal.modalSubtitle = @"可从 Filza 复制路径粘贴，或直接将文件放在 /tmp/";
    modal.headerSymbol = @"doc.text.magnifyingglass";
    modal.fields = @[[GeminiInputFieldSpec fieldWithPlaceholder:@"/tmp/track.gpx" initialText:@"/tmp/" keyboardType:UIKeyboardTypeURL]];
    modal.confirmTitle = @"导入 (WGS-84)";
    modal.secondaryConfirmTitle = @"导入 (GCJ-02)";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *vals) {
        NSString *path = [vals.firstObject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (path.length == 0) return;
        weakSelf.pendingImportSourceIsWGS84 = YES;
        [weakSelf importRouteFromURLAsync:[NSURL fileURLWithPath:path]];
    };
    modal.onSecondaryConfirm = ^(NSArray<NSString *> *vals) {
        NSString *path = [vals.firstObject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (path.length == 0) return;
        weakSelf.pendingImportSourceIsWGS84 = NO;
        [weakSelf importRouteFromURLAsync:[NSURL fileURLWithPath:path]];
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (void)importRouteFromURLAsync:(NSURL *)url {
    self.addressLabel.text = [NSString stringWithFormat:@"正在解析 %@ ...", url.lastPathComponent];
    self.coordLabel.text = @"大文件正在后台 Douglas-Peucker 拐点抽稀，请稍候";
    BOOL isWGS84 = self.pendingImportSourceIsWGS84;

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *err = nil;
        NSArray<NSValue *> *coords = [GPXRouteParser parseCoordinatesFromFileURL:url
                                                                   sourceIsWGS84:isWGS84
                                                                           error:&err];
        NSArray<NSValue *> *finalCoords = (coords.count > 4000)
            ? [GPXRouteParser simplifyCoordinates:coords maxPoints:4000]
            : coords;

        dispatch_async(dispatch_get_main_queue(), ^{
            if (finalCoords.count < 2) {
                [self showToastWithTitle:@"导入失败" message:err.localizedDescription ?: @"未能解析出有效路线，请检查路径或权限。"];
                [self updateRouteSummaryText];
                return;
            }
            self.roadSnapEnabled = NO;
            [self refreshToggleButtons];
            [[SimStorageManager sharedManager] saveRouteWithName:url.lastPathComponent coords:finalCoords];
            [self loadImportedOrGeneratedRoute:finalCoords
                                         label:[NSString stringWithFormat:@"已导入：%@（%lu 点）", url.lastPathComponent, (unsigned long)finalCoords.count]];
            [self showBannerWithText:[NSString stringWithFormat:@"轨迹 %@ 已导入并保存", url.lastPathComponent] accentColor:[GeminiTheme accentEmerald]];
        });
    });
}

- (void)promptGenerateTrackAction {
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = @"生成标准 400m 操场跑道";
    modal.modalSubtitle = @"先切卫星图将准心对准操场中心；0° 为南北向，90° 为东西向";
    modal.headerSymbol = @"sportscourt.fill";
    modal.fields = @[
        [GeminiInputFieldSpec fieldWithPlaceholder:@"跑道偏转角（度，默认 0）" initialText:@"0" keyboardType:UIKeyboardTypeNumbersAndPunctuation],
        [GeminiInputFieldSpec fieldWithPlaceholder:@"目标圈数（如 50）" initialText:[NSString stringWithFormat:@"%ld", (long)MAX(1, self.configuredLaps)] keyboardType:UIKeyboardTypeNumberPad]
    ];
    modal.confirmTitle = @"生成跑道";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *vals) {
        if (!weakSelf || vals.count < 2) return;
        double angle = [vals[0] doubleValue];
        NSInteger laps = MAX(0, [vals[1] integerValue]);
        weakSelf.configuredLaps = laps;
        [SimStorageManager sharedManager].configuredLaps = laps;
        [weakSelf updateLapsButtonTitle];
        weakSelf.closedLoopEnabled = YES;
        weakSelf.roadSnapEnabled = NO;
        [SimStorageManager sharedManager].closedLoopEnabled = YES;
        [weakSelf refreshToggleButtons];
        [weakSelf.speedSegment setSelectedSegmentIndex:1 animated:YES];
        [SimStorageManager sharedManager].transportMode = 1;

        CLLocationCoordinate2D center = weakSelf.mapView.centerCoordinate;
        NSArray<NSValue *> *trackPts = [RouteSimEngine generateStandard400mTrackAroundCenter:center bearingDegrees:angle];
        NSString *trackName = [NSString stringWithFormat:@"400m操场 (%.4f,%.4f)", center.latitude, center.longitude];
        [[SimStorageManager sharedManager] saveRouteWithName:trackName coords:trackPts];
        [weakSelf loadImportedOrGeneratedRoute:trackPts label:[NSString stringWithFormat:@"400m 标准操场 · 计划 %ld 圈", (long)laps]];
        [weakSelf showBannerWithText:[NSString stringWithFormat:@"已生成 400m 标准操场（目标 %ld 圈）", (long)laps] accentColor:[GeminiTheme accentEmerald]];
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (void)promptSetLapsAction {
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = @"设置绕圈次数";
    modal.modalSubtitle = @"输入目标圈数（0 表示无限循环），或点下方快捷预设";
    modal.headerSymbol = @"arrow.triangle.2.circlepath";
    modal.fields = @[
        [GeminiInputFieldSpec fieldWithPlaceholder:@"目标圈数（如 50）"
                                       initialText:[NSString stringWithFormat:@"%ld", (long)self.configuredLaps]
                                      keyboardType:UIKeyboardTypeNumberPad]
    ];
    modal.quickPresets = @[@"5 圈", @"10 圈", @"25 圈", @"50 圈", @"无限"];
    modal.confirmTitle = @"保存圈数";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *vals) {
        if (!weakSelf) return;
        NSInteger laps = MAX(0, [vals.firstObject integerValue]);
        weakSelf.configuredLaps = laps;
        [RouteSimEngine sharedEngine].targetLaps = laps;
        [SimStorageManager sharedManager].configuredLaps = laps;
        [weakSelf updateLapsButtonTitle];
        [weakSelf updateRouteSummaryText];
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (void)loadImportedOrGeneratedRoute:(NSArray<NSValue *> *)coords label:(NSString *)label {
    self.manualDrawEnabled = NO;
    [self clearRouteWaypoints];
    self.plannedRouteCoords = [coords copy];
    [self.waypoints addObjectsFromArray:coords];

    if (coords.count >= 2) {
        [self.mapView setRouteCoordinates:coords];
        [self.mapView setWaypointCoordinates:coords];
        [self.mapView fitCoordinates:coords];
    }

    self.activeRouteName = label ?: @"自定义路线";
    self.addressLabel.text = label;
    self.coordLabel.text = [NSString stringWithFormat:@"已加载 %lu 个轨迹点 · 拟真变道 ±%.1fm · 点击开始出发",
                            (unsigned long)coords.count, self.maxLateralDriftMeters];
}

#pragma mark - UIDocumentPickerDelegate

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    [self importRouteFromURLAsync:url];
}

#pragma mark - 速度滑块与轨迹库

- (void)configureSliderForTransportMode:(RouteTransportMode)mode applyDefault:(BOOL)applyDefault {
    float minKmh = 2.0f, maxKmh = 8.0f, defKmh = 5.0f;
    switch (mode) {
        case RouteTransportModeWalk:  minKmh = 2.0f;  maxKmh = 8.0f;   defKmh = 5.0f;  break;
        case RouteTransportModeRun:   minKmh = 6.0f;  maxKmh = 20.0f;  defKmh = 10.5f; break;
        case RouteTransportModeCycle: minKmh = 10.0f; maxKmh = 35.0f;  defKmh = 18.5f; break;
        case RouteTransportModeDrive: minKmh = 20.0f; maxKmh = 120.0f; defKmh = 50.0f; break;
    }
    self.speedSlider.minimumValue = minKmh;
    self.speedSlider.maximumValue = maxKmh;
    if (applyDefault || self.speedSlider.value < minKmh || self.speedSlider.value > maxKmh) {
        self.speedSlider.value = defKmh;
    }
    [self applyCurrentSliderSpeed];
}

- (void)applyCurrentSliderSpeed {
    double kmh = self.speedSlider.value;
    [RouteSimEngine sharedEngine].customCruiseSpeedMPS = kmh / 3.6;
    [SimStorageManager sharedManager].preferredSpeedKmh = kmh;

    RouteTransportMode mode = (RouteTransportMode)self.speedSegment.selectedSegmentIndex;
    if (mode == RouteTransportModeWalk || mode == RouteTransportModeRun) {
        double minPerKm = 60.0 / fmax(0.5, kmh);
        int mins = (int)minPerKm;
        int secs = (int)llround((minPerKm - mins) * 60.0);
        if (secs == 60) { mins += 1; secs = 0; }
        self.speedValueLabel.text = [NSString stringWithFormat:@"%.1f km/h (%d'%02d\")", kmh, mins, secs];
    } else {
        self.speedValueLabel.text = [NSString stringWithFormat:@"%.1f km/h", kmh];
    }
}

- (void)speedModeChangedAction {
    [self triggerSelectionHaptic];
    RouteTransportMode mode = (RouteTransportMode)self.speedSegment.selectedSegmentIndex;
    [RouteSimEngine sharedEngine].transportMode = mode;
    [SimStorageManager sharedManager].transportMode = mode;
    [self configureSliderForTransportMode:mode applyDefault:YES];
    if ([self isRouteMode] && self.waypoints.count >= 2 && self.roadSnapEnabled && ![RouteSimEngine sharedEngine].isRunning) {
        [self rebuildRoutePolyline];
    }
}

- (void)speedSliderChangedAction:(UISlider *)slider {
    [self applyCurrentSliderSpeed];
}

- (void)showSavedRoutesLibraryAction {
    NSArray<NSDictionary *> *list = [[SimStorageManager sharedManager] loadSavedRoutes];
    if (list.count == 0) {
        [self showBannerWithText:@"轨迹库为空：导入 GPX 或智能生成后会自动保存" accentColor:[GeminiTheme accentBlue]];
        return;
    }

    GeminiLibrarySheetViewController *sheet = [[GeminiLibrarySheetViewController alloc] init];
    sheet.sheetTitle = @"已保存轨迹库";
    sheet.sheetSubtitle = @"点击加载 · 左滑删除单条 · 点铅笔重命名";
    sheet.headerSymbol = @"folder.fill";
    sheet.accentColor = [GeminiTheme accentViolet];

    NSMutableArray<GeminiLibraryItem *> *items = [NSMutableArray arrayWithCapacity:list.count];
    for (NSDictionary *d in list) {
        GeminiLibraryItem *it = [[GeminiLibraryItem alloc] init];
        it.title = d[@"name"] ?: @"未命名轨迹";
        NSInteger cnt = [d[@"count"] integerValue];
        double distM = [d[@"distanceMeters"] doubleValue];
        it.subtitle = (distM > 10.0)
            ? [NSString stringWithFormat:@"%.2f km · %ld 个轨迹点", distM / 1000.0, (long)cnt]
            : [NSString stringWithFormat:@"%ld 个轨迹点", (long)cnt];
        it.symbolName = @"point.topleft.down.curvedto.point.bottomright.up";
        [items addObject:it];
    }
    sheet.items = items;

    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        NSArray<NSDictionary *> *fresh = [[SimStorageManager sharedManager] loadSavedRoutes];
        if (!weakSelf || idx < 0 || (NSUInteger)idx >= fresh.count) return;
        NSDictionary *item = fresh[(NSUInteger)idx];
        NSString *name = item[@"name"] ?: @"未命名轨迹";
        NSArray *packed = item[@"coords"];
        NSMutableArray<NSValue *> *coords = [NSMutableArray arrayWithCapacity:packed.count];
        for (NSArray *pair in packed) {
            if ([pair isKindOfClass:[NSArray class]] && pair.count >= 2) {
                [coords addObject:[NSValue valueWithMKCoordinate:CLLocationCoordinate2DMake([pair[0] doubleValue], [pair[1] doubleValue])]];
            }
        }
        if (coords.count >= 2) {
            weakSelf.roadSnapEnabled = NO;
            [weakSelf refreshToggleButtons];
            [weakSelf loadImportedOrGeneratedRoute:coords label:name];
            [weakSelf showBannerWithText:[NSString stringWithFormat:@"已加载轨迹「%@」", name] accentColor:[GeminiTheme accentViolet]];
        }
    };
    sheet.onDeleteIndex = ^(NSInteger idx) {
        [[SimStorageManager sharedManager] deleteSavedRouteAtIndex:(NSUInteger)idx];
        [weakSelf triggerLightHaptic];
    };
    sheet.onRenameIndex = ^(NSInteger idx, NSString *currentName) {
        GeminiInputModalViewController *rm = [[GeminiInputModalViewController alloc] init];
        rm.modalTitle = @"重命名轨迹";
        rm.headerSymbol = @"pencil";
        rm.fields = @[[GeminiInputFieldSpec fieldWithPlaceholder:@"轨迹名称" initialText:currentName keyboardType:UIKeyboardTypeDefault]];
        rm.confirmTitle = @"保存名称";
        rm.onConfirm = ^(NSArray<NSString *> *vals) {
            [[SimStorageManager sharedManager] renameSavedRouteAtIndex:(NSUInteger)idx toName:vals.firstObject ?: @""];
            [weakSelf showBannerWithText:@"轨迹名称已更新" accentColor:[GeminiTheme accentEmerald]];
        };
        [weakSelf presentViewController:rm animated:NO completion:nil];
    };
    sheet.onClearAll = ^{
        [[SimStorageManager sharedManager] clearSavedRoutes];
        [weakSelf showBannerWithText:@"轨迹库已清空" accentColor:[GeminiTheme accentRose]];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

#pragma mark - 跑者画像与步频可视化

- (void)showRunnerProfilePickerAction {
    RunnerProfileType cur = [RouteSimEngine sharedEngine].runnerProfile;
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"选择模拟人物画像";
    sheet.sheetSubtitle = @"不同人群的步幅与步频生物力学曲线不同";
    sheet.headerSymbol = @"person.fill";
    sheet.options = @[
        [GeminiSheetOption optionWithTitle:@"青年男性" subtitle:@"步幅偏大 · 170~184 步/分" symbolName:@"figure.run" accentColor:[GeminiTheme accentBlue] selected:(cur == RunnerProfileYoungMale)],
        [GeminiSheetOption optionWithTitle:@"青年女性" subtitle:@"步幅稍小 · 174~190 步/分" symbolName:@"figure.run" accentColor:[GeminiTheme accentViolet] selected:(cur == RunnerProfileYoungFemale)],
        [GeminiSheetOption optionWithTitle:@"中年跑者" subtitle:@"步幅适中 · 162~176 步/分" symbolName:@"figure.walk" accentColor:[GeminiTheme accentIndigo] selected:(cur == RunnerProfileMiddleAge)],
        [GeminiSheetOption optionWithTitle:@"长者健走" subtitle:@"小步平缓 · 102~122 步/分" symbolName:@"figure.walk" accentColor:[GeminiTheme accentEmerald] selected:(cur == RunnerProfileSenior)]
    ];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf || idx < 0 || idx > 3) return;
        RunnerProfileType p = (RunnerProfileType)idx;
        [RouteSimEngine sharedEngine].runnerProfile = p;
        [SimStorageManager sharedManager].runnerProfile = p;
        NSString *shortName = [RouteSimEngine displayNameForProfile:p];
        [weakSelf.profileSelectBtn setTitle:shortName forState:UIControlStateNormal];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)updateCadenceVisualWithSPM:(double)spm stride:(double)stride steps:(NSInteger)steps {
    RouteTransportMode mode = (RouteTransportMode)self.speedSegment.selectedSegmentIndex;
    if (mode == RouteTransportModeCycle || mode == RouteTransportModeDrive) {
        self.cadenceStatsLabel.text = @"骑行/驾车模式 · 步频 0";
        [self.cadenceProgressBar setProgress:0.02 animated:YES];
        return;
    }

    if (spm <= 1.0) {
        self.cadenceStatsLabel.text = [NSString stringWithFormat:@"步频 0 步/分 · 累计 %ld 步", (long)steps];
        [self.cadenceProgressBar setProgress:0.02 animated:YES];
        return;
    }

    self.cadenceStatsLabel.text = [NSString stringWithFormat:@"%.0f 步/分 · 步幅 %.2fm · %ld 步", spm, stride, (long)steps];
    CGFloat ratio = (CGFloat)fmax(0.08, fmin(1.0, (spm - 80.0) / 120.0));
    self.cadenceProgressBar.gradientCGColors = (spm >= 160.0)
        ? [GeminiTheme runningGradientCGColors]
        : [GeminiTheme progressGradientCGColors];
    [self.cadenceProgressBar setProgress:ratio animated:YES];
}

#pragma mark - 单点选点与状态显示

- (CLLocationCoordinate2D)effectiveWGS84Coordinate {
    if (self.gcjConvertEnabled) {
        return [CoordTransform gcj02ToWgs84:self.selectedMapCoord];
    }
    return self.selectedMapCoord;
}

- (void)selectMapCoordinate:(CLLocationCoordinate2D)coord centerMap:(BOOL)centerMap {
    self.hasUserSelectedCustomPoint = YES;
    self.selectedMapCoord = coord;
    // 单点模式以屏幕中心准心为准，不叠放多余的蓝紫圆点（避免与系统定位蓝点混淆）
    [self.mapView setSelectedPinCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
    if (centerMap) {
        [self.mapView setCenterCoordinate:coord zoomLevel:15.5 animated:YES];
    }
    [self updateCoordinateDisplay];
    [self scheduleDebouncedReverseGeocode:coord];
}

- (void)scheduleDebouncedReverseGeocode:(CLLocationCoordinate2D)coord {
    self.geocodeGeneration += 1;
    uint64_t gen = self.geocodeGeneration;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.42 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || weakSelf.geocodeGeneration != gen) return;
        [weakSelf reverseGeocodeCoordinate:coord];
    });
}

- (void)updateCoordinateDisplay {
    if ([self isRouteMode]) return;
    CLLocationCoordinate2D wgs = [self effectiveWGS84Coordinate];
    self.addressLabel.text = self.selectedAddress ?: @"已选位置";
    self.coordLabel.text = [NSString stringWithFormat:@"选点 %.6f, %.6f\n注入 %.6f, %.6f (WGS-84)",
                            self.selectedMapCoord.latitude, self.selectedMapCoord.longitude,
                            wgs.latitude, wgs.longitude];
}

- (void)updateRouteSummaryText {
    if (![self isRouteMode]) return;
    if (self.plannedRouteCoords.count == 0 && self.waypoints.count == 0) {
        self.addressLabel.text = self.manualDrawEnabled ? @"手动画线已开启：请点击地图加点" : @"点「导入 / 操场」加载轨迹或生成操场";
        self.coordLabel.text = @"已默认防误触锁定，滑动地图不会意外产生轨迹";
    } else if (self.waypoints.count == 1) {
        self.addressLabel.text = @"已选起点，请继续点击地图添加节点";
        self.coordLabel.text = @"至少需要 2 个点（或直接导入 GPX / 生成 400m 操场）";
    } else if (![RouteSimEngine sharedEngine].isRunning) {
        NSString *lapStr = (self.configuredLaps == 0) ? @"无限循环" : [NSString stringWithFormat:@"目标 %ld 圈", (long)self.configuredLaps];
        self.addressLabel.text = [NSString stringWithFormat:@"路线就绪 · %lu 点 · %@", (unsigned long)self.plannedRouteCoords.count, lapStr];
        NSString *varStr = self.organicVariationEnabled
            ? [NSString stringWithFormat:@"每圈变道 ±%.1fm · %@", self.maxLateralDriftMeters, self.randomizeStartPointEnabled ? @"随机起点" : @"固定起点"]
            : @"严格沿基准线";
        self.coordLabel.text = [NSString stringWithFormat:@"%@ · %@", self.closedLoopEnabled ? @"闭环绕圈" : @"往返折返", varStr];
    }
}

- (void)updateStatusBadge {
    RouteSimEngine *route = [RouteSimEngine sharedEngine];
    LocationSimEngine *sim = [LocationSimEngine sharedEngine];
    if (route.isRunning) {
        BOOL paused = route.isPaused;
        [self.statusBadge setText:(paused ? @"路线已暂停" : @"路线推进中")
                      accentColor:[GeminiTheme accentCoral]
                          pulsing:!paused];
        self.hudStatusDot.backgroundColor = [GeminiTheme accentCoral];
        self.topDiagBtn.statusDotColor = [GeminiTheme accentCoral];
        self.activeSimBanner.hidden = NO;
        self.hudCardView.hidden = YES;
        self.activeBannerIcon.image = [self symbolImageNamed:@"figure.run" pointSize:14.5 weight:UIImageSymbolWeightSemibold];
        self.activeBannerTitle.text = [NSString stringWithFormat:@"%@ · 第 %ld/%ld 圈",
                                       (self.activeRouteName ?: @"路线模拟"), (long)route.currentLap, (long)route.targetLaps];
        self.activeBannerSub.text = [NSString stringWithFormat:@"累计 %.2f km · %@",
                                     route.cumulativeDistance / 1000.0, (paused ? @"已暂停" : @"全系统实时推进中")];
    } else if (sim.isSimulating) {
        [self.statusBadge setText:@"全局定位生效"
                      accentColor:[GeminiTheme accentEmerald]
                          pulsing:YES];
        self.hudStatusDot.backgroundColor = [GeminiTheme accentEmerald];
        self.topDiagBtn.statusDotColor = [GeminiTheme accentEmerald];
        self.activeSimBanner.hidden = NO;
        self.hudCardView.hidden = YES;
        self.activeBannerIcon.image = [self symbolImageNamed:@"location.fill" pointSize:14.5 weight:UIImageSymbolWeightSemibold];
        self.activeBannerTitle.text = [NSString stringWithFormat:@"已锁定 · %@",
                                       (sim.activeLocationName.length > 0 ? sim.activeLocationName : self.selectedAddress)];
        self.activeBannerSub.text = [NSString stringWithFormat:@"WGS %.5f, %.5f · 海拔 %.0fm · 后台保活中",
                                     sim.activeWGS84Coordinate.latitude, sim.activeWGS84Coordinate.longitude, sim.activeAltitude];
    } else {
        [self.statusBadge setText:@"真实定位"
                      accentColor:[GeminiTheme textSecondaryColor]
                          pulsing:NO];
        self.hudStatusDot.backgroundColor = [UIColor systemGrayColor];
        self.topDiagBtn.statusDotColor = [UIColor systemGrayColor];
        self.activeSimBanner.hidden = YES;
        self.hudCardView.hidden = NO;
    }
    if (!self.activeSimBanner.hidden) {
        self.activeBannerGrad.frame = self.activeSimBanner.bounds;
    }
}

- (void)reverseGeocodeCoordinate:(CLLocationCoordinate2D)coord {
    [self.geocoder cancelGeocode];
    CLLocation *loc = [[CLLocation alloc] initWithLatitude:coord.latitude longitude:coord.longitude];
    __weak typeof(self) weakSelf = self;
    [self.geocoder reverseGeocodeLocation:loc completionHandler:^(NSArray<CLPlacemark *> * _Nullable placemarks, NSError * _Nullable error) {
        if (!weakSelf) return;
        CLPlacemark *pm = placemarks.firstObject;
        if (pm) {
            NSMutableArray *parts = [NSMutableArray array];
            if (pm.locality.length) [parts addObject:pm.locality];
            if (pm.subLocality.length) [parts addObject:pm.subLocality];
            if (pm.name.length) [parts addObject:pm.name];
            weakSelf.selectedAddress = parts.count > 0 ? [parts componentsJoinedByString:@" · "] : @"已选位置";
        } else {
            weakSelf.selectedAddress = @"自定义选点位置";
        }
        [weakSelf updateCoordinateDisplay];
    }];
}

#pragma mark - 路线节点与道路规划

- (void)addRouteWaypoint:(CLLocationCoordinate2D)coord {
    [self.waypoints addObject:[NSValue valueWithMKCoordinate:coord]];
    [self.mapView setWaypointCoordinates:self.waypoints];
    [self rebuildRoutePolyline];
}

- (void)clearRouteWaypoints {
    [[RouteSimEngine sharedEngine] stopAndKeepLocation:YES];
    [self.waypoints removeAllObjects];
    [self.mapView setWaypointCoordinates:nil];
    [self.mapView setRouteCoordinates:nil];
    [self.mapView setActualTrailCoordinates:nil];
    [self.mapView setMovingRunnerCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
    self.plannedRouteCoords = nil;
    [self refreshUIForCurrentMode];
}

- (void)rebuildRoutePolyline {
    if (self.waypoints.count < 2) {
        self.plannedRouteCoords = [self.waypoints copy];
        [self.mapView setRouteCoordinates:nil];
        [self updateRouteSummaryText];
        return;
    }

    if (!self.roadSnapEnabled) {
        [self applyRouteCoordinates:[self.waypoints copy]];
        return;
    }

    self.addressLabel.text = @"正在规划真实道路轨迹...";
    NSUInteger segmentCount = self.waypoints.count - 1;
    NSMutableArray<NSArray<NSValue *> *> *segmentResults = [NSMutableArray arrayWithCapacity:segmentCount];
    for (NSUInteger i = 0; i < segmentCount; i++) {
        [segmentResults addObject:@[]];
    }

    dispatch_group_t group = dispatch_group_create();
    MKDirectionsTransportType transport = (self.speedSegment.selectedSegmentIndex == 3)
        ? MKDirectionsTransportTypeAutomobile
        : MKDirectionsTransportTypeWalking;

    for (NSUInteger i = 0; i < segmentCount; i++) {
        CLLocationCoordinate2D c1 = [self.waypoints[i] MKCoordinateValue];
        CLLocationCoordinate2D c2 = [self.waypoints[i + 1] MKCoordinateValue];

        MKDirectionsRequest *req = [[MKDirectionsRequest alloc] init];
        req.source = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c1]];
        req.destination = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c2]];
        req.transportType = transport;

        dispatch_group_enter(group);
        MKDirections *directions = [[MKDirections alloc] initWithRequest:req];
        [directions calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse * _Nullable response, NSError * _Nullable error) {
            MKRoute *route = response.routes.firstObject;
            if (route && route.polyline.pointCount >= 2) {
                NSUInteger count = route.polyline.pointCount;
                CLLocationCoordinate2D *coords = malloc(sizeof(CLLocationCoordinate2D) * count);
                [route.polyline getCoordinates:coords range:NSMakeRange(0, count)];
                NSMutableArray<NSValue *> *pts = [NSMutableArray arrayWithCapacity:count];
                for (NSUInteger k = 0; k < count; k++) {
                    [pts addObject:[NSValue valueWithMKCoordinate:coords[k]]];
                }
                free(coords);
                segmentResults[i] = pts;
            } else {
                segmentResults[i] = @[[NSValue valueWithMKCoordinate:c1], [NSValue valueWithMKCoordinate:c2]];
            }
            dispatch_group_leave(group);
        }];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (!weakSelf) return;
        NSMutableArray<NSValue *> *merged = [NSMutableArray array];
        for (NSArray<NSValue *> *seg in segmentResults) {
            for (NSUInteger k = 0; k < seg.count; k++) {
                if (merged.count > 0 && k == 0) continue;
                [merged addObject:seg[k]];
            }
        }
        [weakSelf applyRouteCoordinates:merged];
    });
}

- (void)applyRouteCoordinates:(NSArray<NSValue *> *)coords {
    self.plannedRouteCoords = [coords copy];
    [self.mapView setRouteCoordinates:coords];
    if (coords.count >= 2) {
        NSString *saveName = (self.activeRouteName.length > 0) ? self.activeRouteName : @"自定义手绘路线";
        [[SimStorageManager sharedManager] saveRouteWithName:saveName coords:coords];
    }
    [self updateRouteSummaryText];
}

#pragma mark - 启动与停止控制

- (void)startAction {
    [self triggerMediumHaptic];
    if ([self isRouteMode]) {
        RouteSimEngine *engine = [RouteSimEngine sharedEngine];
        if (engine.isRunning) {
            if (engine.isPaused) {
                [engine resume];
                [self showBannerWithText:@"已继续路线模拟" accentColor:[GeminiTheme accentCoral]];
            } else {
                [engine pause];
                [self showBannerWithText:@"路线模拟已暂停" accentColor:[UIColor systemGrayColor]];
            }
            [self refreshUIForCurrentMode];
            return;
        }

        if (self.plannedRouteCoords.count < 2) {
            [self showBannerWithText:@"请先点「导入 / 操场」加载轨迹或生成操场" accentColor:[GeminiTheme accentCoral]];
            return;
        }
        self.lastNotifiedLap = 1;
        [self.mapView setActualTrailCoordinates:nil];
        engine.transportMode = (RouteTransportMode)self.speedSegment.selectedSegmentIndex;
        engine.customCruiseSpeedMPS = self.speedSlider.value / 3.6;
        engine.closedLoopEnabled = self.closedLoopEnabled;
        engine.targetLaps = self.configuredLaps;
        engine.trafficStopEnabled = self.trafficStopEnabled;
        engine.convertGCJ02ToWGS84 = self.gcjConvertEnabled;
        engine.organicVariationEnabled = self.organicVariationEnabled;
        engine.randomizeStartPointEnabled = self.randomizeStartPointEnabled;
        engine.maxLateralDriftMeters = self.maxLateralDriftMeters;
        engine.activeRouteTitle = self.activeRouteName;
        [engine startRouteWithMapCoordinates:self.plannedRouteCoords];
        [self refreshUIForCurrentMode];
        [self showBannerWithText:@"已启动拟真路线模拟（橙线为实时变异轨迹）" accentColor:[GeminiTheme accentCoral]];
        return;
    }

    [[RouteSimEngine sharedEngine] stopAndKeepLocation:YES];
    [self.mapView setMovingRunnerCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
    self.selectedMapCoord = self.mapView.centerCoordinate;
    self.hasUserSelectedCustomPoint = YES;
    [self updateCoordinateDisplay];
    CLLocationCoordinate2D wgs = [self effectiveWGS84Coordinate];

    // 跨城瞬移风控冷却提醒（5 分钟内跳跃 > 50km）
    LocationSimEngine *sim = [LocationSimEngine sharedEngine];
    if (sim.lastTeleportDate && CLLocationCoordinate2DIsValid(sim.lastTeleportCoordinate)) {
        NSTimeInterval dt = [[NSDate date] timeIntervalSinceDate:sim.lastTeleportDate];
        CLLocationDistance jump = [LocationSimEngine distanceFromCoordinate:sim.lastTeleportCoordinate toCoordinate:wgs];
        if (dt < 300.0 && jump > 50000.0) {
            GeminiInputModalViewController *warn = [[GeminiInputModalViewController alloc] init];
            warn.modalTitle = @"跨城瞬移风控提示";
            warn.modalSubtitle = [NSString stringWithFormat:@"新目标距上次定位 %.0f km，间隔仅 %.0f 秒。高频跨城可能触发部分 App 异地校验，确认立即切换？",
                                  jump / 1000.0, dt];
            warn.headerSymbol = @"exclamationmark.triangle.fill";
            warn.fields = @[];
            warn.confirmTitle = @"确认切换";
            __weak typeof(self) weakSelf = self;
            warn.onConfirm = ^(NSArray<NSString *> *values) {
                [weakSelf commitSinglePointLockWithWGS84:wgs];
            };
            [self presentViewController:warn animated:NO completion:nil];
            return;
        }
    }
    [self commitSinglePointLockWithWGS84:wgs];
}

- (void)commitSinglePointLockWithWGS84:(CLLocationCoordinate2D)wgs {
    SimStorageManager *store = [SimStorageManager sharedManager];
    NSError *err = nil;
    BOOL ok = [[LocationSimEngine sharedEngine] startSimulationWithWGS84Coordinate:wgs
                                                                          altitude:store.singlePointAltitude
                                                                horizontalAccuracy:store.singlePointAccuracy
                                                                        jitterMode:(LocationJitterMode)store.singlePointJitterMode
                                                                      locationName:self.selectedAddress
                                                                             error:&err];
    [self updateStatusBadge];
    if ([self isJoystickMode]) {
        [self.startButton setTitle:(ok ? @"重置摇杆起点" : @"锁定中心为起点") forState:UIControlStateNormal];
    }

    if (ok) {
        [self showBannerWithText:@"全局定位已锁定 · 支持后台保活" accentColor:[GeminiTheme accentEmerald]];
    } else {
        [self showToastWithTitle:@"开启失败" message:err.localizedDescription ?: @"未知错误"];
    }
}

- (void)stopAction {
    [self triggerMediumHaptic];
    [[RouteSimEngine sharedEngine] stopAndKeepLocation:NO];
    [self.mapView setActualTrailCoordinates:nil];
    [self.mapView setMovingRunnerCoordinate:kCLLocationCoordinate2DInvalid valid:NO];
    NSError *err = nil;
    BOOL ok = [[LocationSimEngine sharedEngine] stopSimulationWithError:&err];
    // 重启系统定位监听，促使 iOS 尽快拉取新的真实 GPS/Wi-Fi 坐标
    [self.locationManager stopUpdatingLocation];
    [self.locationManager startUpdatingLocation];
    [self refreshUIForCurrentMode];

    if (ok) {
        [self showBannerWithText:@"已还原真实 GPS 定位" accentColor:[GeminiTheme accentRose]];
    } else {
        [self showToastWithTitle:@"还原失败" message:err.localizedDescription ?: @"未知错误"];
    }
}

- (void)centerOnUserLocationAction {
    [self triggerLightHaptic];
    if (self.hasLiveGPSCoord) {
        CLLocationCoordinate2D displayCoord = self.gcjConvertEnabled ? [CoordTransform wgs84ToGcj02:self.lastLiveGPSCoord] : self.lastLiveGPSCoord;
        [self.mapView setCenterCoordinate:displayCoord zoomLevel:15.5 animated:YES];
    } else {
        [self showBannerWithText:@"暂无真实 GPS 信号，请检查定位服务权限" accentColor:[GeminiTheme accentCoral]];
    }
}

#pragma mark - RouteSimEngineDelegate

- (NSString *)formatElapsedSeconds:(NSTimeInterval)seconds {
    NSInteger s = (NSInteger)llround(seconds);
    NSInteger hrs = s / 3600;
    NSInteger mins = (s % 3600) / 60;
    NSInteger rem = s % 60;
    if (hrs > 0) {
        return [NSString stringWithFormat:@"%ld:%02ld:%02ld", (long)hrs, (long)mins, (long)rem];
    }
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)mins, (long)rem];
}

- (void)routeSimDidUpdateMapCoordinate:(CLLocationCoordinate2D)mapCoord
                                course:(CLLocationDirection)course
                          currentSpeed:(double)speedMPS
                           phaseStatus:(NSString *)phaseStatus
                            currentLap:(NSInteger)currentLap
                            targetLaps:(NSInteger)targetLaps
                      traveledDistance:(CLLocationDistance)traveled
                         totalDistance:(CLLocationDistance)total
                    cumulativeDistance:(CLLocationDistance)cumulativeDistance
                        elapsedSeconds:(NSTimeInterval)elapsedSeconds
                    lateralDriftMeters:(double)lateralDriftMeters
                            cadenceSPM:(double)cadenceSPM
                          strideLength:(double)strideLengthMeters
                            totalSteps:(NSInteger)totalSteps
                           actualTrail:(NSArray<NSValue *> *)actualTrail {
    // 单次合批更新地图层，减少 75% 矢量重绘开销
    [self.mapView updateRunnerCoordinate:mapCoord
                                 userGPS:mapCoord
                                 heading:course
                             actualTrail:actualTrail];
    if (self.followRunnerEnabled) {
        [self.mapView setCenterCoordinate:mapCoord animated:YES];
    }

    if (currentLap > self.lastNotifiedLap) {
        self.lastNotifiedLap = currentLap;
        [self triggerLightHaptic];
    }

    if ([self isRouteMode]) {
        double kmh = speedMPS * 3.6;
        double cumKm = cumulativeDistance / 1000.0;
        NSString *timeStr = [self formatElapsedSeconds:elapsedSeconds];
        NSString *lapText = (targetLaps > 0)
            ? [NSString stringWithFormat:@"第 %ld/%ld 圈", (long)currentLap, (long)targetLaps]
            : [NSString stringWithFormat:@"第 %ld 圈", (long)currentLap];
        self.addressLabel.text = [NSString stringWithFormat:@"%@ · %.2f km · %@ · %.1f km/h",
                                  lapText, cumKm, timeStr, kmh];
        self.coordLabel.text = [NSString stringWithFormat:@"%@ · 偏 %+.1fm · 本圈 %.0f/%.0fm",
                                phaseStatus ?: @"巡航", lateralDriftMeters, traveled, total];
        [self updateCadenceVisualWithSPM:cadenceSPM stride:strideLengthMeters steps:totalSteps];

        if (targetLaps > 0 && total > 1.0) {
            CGFloat overallProgress = ((CGFloat)(currentLap - 1) + (CGFloat)(traveled / total)) / (CGFloat)targetLaps;
            [self.runProgressBar setProgress:overallProgress animated:YES];
        } else if (total > 1.0) {
            [self.runProgressBar setProgress:(CGFloat)(traveled / total) animated:YES];
        }
    }
    [self updateStatusBadge];
}

- (void)routeSimDidFinishWithCompletedLaps:(NSInteger)completedLaps
                        cumulativeDistance:(CLLocationDistance)cumulativeDistance
                            elapsedSeconds:(NSTimeInterval)elapsedSeconds {
    [self triggerMediumHaptic];
    [self refreshUIForCurrentMode];
    NSString *msg = [NSString stringWithFormat:@"已完成全部 %ld 圈 · 累计 %.2f 公里 · 用时 %@，当前已停留在终点位置。",
                     (long)completedLaps, cumulativeDistance / 1000.0, [self formatElapsedSeconds:elapsedSeconds]];
    [self showToastWithTitle:@"路线模拟完成" message:msg];
}

#pragma mark - FastTileMapViewDelegate

- (void)tileMapViewDidChangeRegion:(FastTileMapView *)mapView {
    [self updateLiveHudForce:NO];
    if (![self isRouteMode]) {
        self.selectedMapCoord = mapView.centerCoordinate;
        self.hasUserSelectedCustomPoint = YES;
        [self updateCoordinateDisplay];
        [self scheduleDebouncedReverseGeocode:self.selectedMapCoord];
    }
}

- (void)tileMapView:(FastTileMapView *)mapView didTapCoordinate:(CLLocationCoordinate2D)coordinate {
    if ([self isRouteMode]) {
        if (self.manualDrawEnabled) {
            [self addRouteWaypoint:coordinate];
        }
    } else {
        [self.mapView setCenterCoordinate:coordinate animated:YES];
        [self selectMapCoordinate:coordinate centerMap:NO];
    }
}

- (void)tileMapView:(FastTileMapView *)mapView didFailTileNetworkWithError:(NSError *)error {
    [self showToastWithTitle:@"地图瓦片加载受限"
                     message:[NSString stringWithFormat:@"网络请求失败（%@）。请到手机「设置 → 无线局域网 / 蜂窝网络」确认已允许联网。", error.localizedDescription]];
}

#pragma mark - 手动输入坐标 & 收藏夹

- (void)showManualInputAction {
    GeminiOptionSheetViewController *sheet = [[GeminiOptionSheetViewController alloc] init];
    sheet.sheetTitle = @"选择输入坐标系";
    sheet.sheetSubtitle = @"高德/腾讯/微信选 GCJ-02；百度选 BD-09；原始 GPS 选 WGS-84";
    sheet.headerSymbol = @"scope";
    sheet.options = @[
        [GeminiSheetOption optionWithTitle:@"GCJ-02（高德 / 腾讯 / 微信）" subtitle:@"国内主流地图拾取坐标" symbolName:@"map.fill" accentColor:[GeminiTheme accentBlue] selected:NO],
        [GeminiSheetOption optionWithTitle:@"WGS-84（标准 GPS）" subtitle:@"国际标准经纬度" symbolName:@"globe" accentColor:[GeminiTheme accentIndigo] selected:NO],
        [GeminiSheetOption optionWithTitle:@"BD-09（百度地图）" subtitle:@"百度地图拾取坐标" symbolName:@"location.fill" accentColor:[GeminiTheme accentCoral] selected:NO]
    ];
    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        if (!weakSelf) return;
        [weakSelf promptCoordinateInputWithSystem:idx];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

- (void)promptCoordinateInputWithSystem:(NSInteger)coordSystem {
    NSString *sysName = (coordSystem == 0) ? @"GCJ-02" : (coordSystem == 1 ? @"WGS-84" : @"BD-09");
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = [NSString stringWithFormat:@"输入 %@ 坐标", sysName];
    modal.modalSubtitle = @"请输入十进制度数（如 39.9087, 116.3975）";
    modal.headerSymbol = @"scope";
    modal.fields = @[
        [GeminiInputFieldSpec fieldWithPlaceholder:@"纬度 Latitude（如 39.9087）" initialText:nil keyboardType:UIKeyboardTypeDecimalPad],
        [GeminiInputFieldSpec fieldWithPlaceholder:@"经度 Longitude（如 116.3975）" initialText:nil keyboardType:UIKeyboardTypeDecimalPad]
    ];
    modal.confirmTitle = @"定位到该坐标";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *vals) {
        if (!weakSelf || vals.count < 2) return;
        double lat = [vals[0] doubleValue];
        double lon = [vals[1] doubleValue];
        CLLocationCoordinate2D raw = CLLocationCoordinate2DMake(lat, lon);
        if (!CLLocationCoordinate2DIsValid(raw) || (lat == 0.0 && lon == 0.0)) {
            [weakSelf showToastWithTitle:@"输入无效" message:@"请输入合法的经纬度数值。"];
            return;
        }
        CLLocationCoordinate2D displayCoord = raw;
        if (coordSystem == 1) {
            displayCoord = [CoordTransform wgs84ToGcj02:raw];
        } else if (coordSystem == 2) {
            displayCoord = [CoordTransform bd09ToGcj02:raw];
        }
        weakSelf.gcjConvertEnabled = YES;
        [SimStorageManager sharedManager].gcjConvertEnabled = YES;
        [weakSelf refreshToggleButtons];
        if ([weakSelf isRouteMode] && weakSelf.manualDrawEnabled) {
            [weakSelf addRouteWaypoint:displayCoord];
        } else {
            [weakSelf selectMapCoordinate:displayCoord centerMap:YES];
        }
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (void)saveCurrentFavoriteAction {
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = @"收藏当前位置";
    modal.modalSubtitle = @"为该地点起一个方便识别的名称";
    modal.headerSymbol = @"star.fill";
    modal.fields = @[
        [GeminiInputFieldSpec fieldWithPlaceholder:@"地点名称" initialText:self.selectedAddress keyboardType:UIKeyboardTypeDefault]
    ];
    modal.confirmTitle = @"保存收藏";
    __weak typeof(self) weakSelf = self;
    modal.onConfirm = ^(NSArray<NSString *> *vals) {
        if (!weakSelf) return;
        NSString *name = [vals.firstObject stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = @"未命名地点";
        [[SimStorageManager sharedManager] addFavoriteWithName:name coordinate:weakSelf.selectedMapCoord];
        [weakSelf showBannerWithText:[NSString stringWithFormat:@"已收藏“%@”", name] accentColor:[GeminiTheme accentEmerald]];
    };
    [self presentViewController:modal animated:NO completion:nil];
}

- (void)showFavoritesAction {
    NSArray<NSDictionary *> *list = [[SimStorageManager sharedManager] loadFavorites];
    if (list.count == 0) {
        [self showBannerWithText:@"收藏夹为空：在单点模式下点「收藏此点」即可添加" accentColor:[GeminiTheme accentBlue]];
        return;
    }

    GeminiLibrarySheetViewController *sheet = [[GeminiLibrarySheetViewController alloc] init];
    sheet.sheetTitle = @"常用收藏位置";
    sheet.sheetSubtitle = @"点击跳转 · 左滑删除单条 · 点铅笔重命名";
    sheet.headerSymbol = @"bookmark.fill";
    sheet.accentColor = [GeminiTheme accentBlue];

    NSMutableArray<GeminiLibraryItem *> *items = [NSMutableArray arrayWithCapacity:list.count];
    for (NSDictionary *d in list) {
        GeminiLibraryItem *it = [[GeminiLibraryItem alloc] init];
        it.title = d[@"name"] ?: @"未命名";
        it.subtitle = [NSString stringWithFormat:@"%.6f, %.6f", [d[@"lat"] doubleValue], [d[@"lon"] doubleValue]];
        it.symbolName = @"mappin.circle.fill";
        [items addObject:it];
    }
    sheet.items = items;

    __weak typeof(self) weakSelf = self;
    sheet.onSelectIndex = ^(NSInteger idx) {
        NSArray<NSDictionary *> *fresh = [[SimStorageManager sharedManager] loadFavorites];
        if (!weakSelf || idx < 0 || (NSUInteger)idx >= fresh.count) return;
        NSDictionary *item = fresh[(NSUInteger)idx];
        CLLocationCoordinate2D c = CLLocationCoordinate2DMake([item[@"lat"] doubleValue], [item[@"lon"] doubleValue]);
        weakSelf.selectedAddress = item[@"name"] ?: @"未命名";
        [weakSelf selectMapCoordinate:c centerMap:YES];
    };
    sheet.onDeleteIndex = ^(NSInteger idx) {
        [[SimStorageManager sharedManager] deleteFavoriteAtIndex:(NSUInteger)idx];
        [weakSelf triggerLightHaptic];
    };
    sheet.onRenameIndex = ^(NSInteger idx, NSString *currentName) {
        GeminiInputModalViewController *rm = [[GeminiInputModalViewController alloc] init];
        rm.modalTitle = @"重命名收藏地点";
        rm.headerSymbol = @"pencil";
        rm.fields = @[[GeminiInputFieldSpec fieldWithPlaceholder:@"地点名称" initialText:currentName keyboardType:UIKeyboardTypeDefault]];
        rm.confirmTitle = @"保存名称";
        rm.onConfirm = ^(NSArray<NSString *> *vals) {
            [[SimStorageManager sharedManager] renameFavoriteAtIndex:(NSUInteger)idx toName:vals.firstObject ?: @""];
            [weakSelf showBannerWithText:@"收藏名称已更新" accentColor:[GeminiTheme accentEmerald]];
        };
        [weakSelf presentViewController:rm animated:NO completion:nil];
    };
    sheet.onClearAll = ^{
        [[SimStorageManager sharedManager] clearFavorites];
        [weakSelf showBannerWithText:@"收藏夹已清空" accentColor:[GeminiTheme accentRose]];
    };
    [self presentViewController:sheet animated:NO completion:nil];
}

#pragma mark - CLLocationManagerDelegate

- (void)locationManager:(CLLocationManager *)manager didUpdateLocations:(NSArray<CLLocation *> *)locations {
    CLLocation *latest = locations.lastObject;
    if (!latest) return;
    self.lastLiveGPSCoord = latest.coordinate;
    self.hasLiveGPSCoord = YES;
    [self updateLiveHudForce:NO];
    if (self.presentedDiagSheet) {
        [self.presentedDiagSheet refreshWithSystemLocation:latest];
    }

    // 跑步推进时由 RouteSimEngine 合批渲染，避免模拟坐标回流造成重复重绘
    if (![RouteSimEngine sharedEngine].isRunning) {
        CLLocationCoordinate2D displayGPS = self.gcjConvertEnabled ? [CoordTransform wgs84ToGcj02:latest.coordinate] : latest.coordinate;
        [self.mapView setUserGPSCoordinate:displayGPS valid:YES];
        if (!self.hasCenteredInitialLocation) {
            self.hasCenteredInitialLocation = YES;
            [self.mapView setCenterCoordinate:displayGPS zoomLevel:15.5 animated:NO];
            if (!self.hasUserSelectedCustomPoint) {
                self.selectedMapCoord = displayGPS;
                [self updateCoordinateDisplay];
                [self scheduleDebouncedReverseGeocode:displayGPS];
            }
        }
    }
}

- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager {
    [self.locationManager startUpdatingLocation];
    if ([CLLocationManager headingAvailable]) {
        [self.locationManager startUpdatingHeading];
    }
}

- (void)locationManager:(CLLocationManager *)manager didUpdateHeading:(CLHeading *)newHeading {
    if ([RouteSimEngine sharedEngine].isRunning && ![RouteSimEngine sharedEngine].isPaused) {
        return;
    }
    double heading = (newHeading.trueHeading >= 0.0) ? newHeading.trueHeading : newHeading.magneticHeading;
    if (heading >= 0.0) {
        [self.mapView setUserHeadingDegrees:heading valid:YES];
    }
}

#pragma mark - Gemini 毛玻璃提示弹窗（替代系统 UIAlertController）

- (void)showToastWithTitle:(NSString *)title message:(NSString *)message {
    GeminiInputModalViewController *modal = [[GeminiInputModalViewController alloc] init];
    modal.modalTitle = title ?: @"提示";
    modal.modalSubtitle = message;
    modal.headerSymbol = @"sparkles";
    modal.fields = @[];
    modal.confirmTitle = @"好的";
    [self presentViewController:modal animated:NO completion:nil];
}

#pragma mark - v3.4 全局搜索 / 定位自检仪 / 高级参数 / 虚拟摇杆 / GPX 导出

- (void)openPlaceSearchAction {
    [self triggerLightHaptic];
    PlaceSearchSheetViewController *sheet = [[PlaceSearchSheetViewController alloc] init];
    sheet.searchRegion = [self.mapView currentMKRegion];
    sheet.gcjConvertEnabled = self.gcjConvertEnabled;
    __weak typeof(self) weakSelf = self;
    sheet.onSelectCoordinate = ^(CLLocationCoordinate2D mapCoord, NSString *displayName, BOOL lockImmediately) {
        if (!weakSelf) return;
        weakSelf.selectedAddress = displayName;
        [weakSelf selectMapCoordinate:mapCoord centerMap:YES];
        weakSelf.topSearchLabel.text = displayName;
        if (lockImmediately) {
            if ([weakSelf isRouteMode]) {
                [weakSelf.modeSegment setSelectedSegmentIndex:0 animated:YES];
                [weakSelf refreshUIForCurrentModeAnimated:YES];
            }
            [weakSelf commitSinglePointLockWithWGS84:[weakSelf effectiveWGS84Coordinate]];
        }
    };
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showDiagnosticsAction {
    [self triggerLightHaptic];
    SimDiagnosticsSheetViewController *diag = [[SimDiagnosticsSheetViewController alloc] init];
    if (self.hasLiveGPSCoord) {
        diag.latestSystemLocation = [[CLLocation alloc] initWithLatitude:self.lastLiveGPSCoord.latitude
                                                               longitude:self.lastLiveGPSCoord.longitude];
    }
    __weak typeof(self) weakSelf = self;
    diag.onRequestRefreshLocation = ^{
        [weakSelf.locationManager stopUpdatingLocation];
        [weakSelf.locationManager startUpdatingLocation];
    };
    diag.onRequestStopSimulation = ^{
        [weakSelf stopAction];
    };
    self.presentedDiagSheet = diag;
    [self presentViewController:diag animated:YES completion:nil];
}

- (void)showSinglePointConfigAction {
    [self triggerLightHaptic];
    SinglePointConfigSheetViewController *cfg = [[SinglePointConfigSheetViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    cfg.onSettingsChanged = ^(double altitude, double accuracy, LocationJitterMode jitterMode, BOOL autoDarkMap) {
        if (!weakSelf) return;
        weakSelf.mapView.autoDarkMapEnabled = autoDarkMap;
        if ([LocationSimEngine sharedEngine].isSimulating && ![RouteSimEngine sharedEngine].isRunning) {
            [weakSelf commitSinglePointLockWithWGS84:[weakSelf effectiveWGS84Coordinate]];
        } else {
            [weakSelf showBannerWithText:@"单点高级参数已保存" accentColor:[GeminiTheme accentIndigo]];
        }
    };
    [self presentViewController:cfg animated:YES completion:nil];
}

- (void)joystickDidMoveWithEastMeters:(double)eastMeters
                          northMeters:(double)northMeters
                             speedMPS:(double)speedMPS
                        courseDegrees:(double)courseDegrees {
    LocationSimEngine *sim = [LocationSimEngine sharedEngine];
    if (!sim.isSimulating) {
        self.selectedMapCoord = self.mapView.centerCoordinate;
        self.hasUserSelectedCustomPoint = YES;
        CLLocationCoordinate2D wgs = [self effectiveWGS84Coordinate];
        SimStorageManager *store = [SimStorageManager sharedManager];
        [sim startSimulationWithWGS84Coordinate:wgs
                                       altitude:store.singlePointAltitude
                             horizontalAccuracy:store.singlePointAccuracy
                                     jitterMode:LocationJitterModeStationary
                                   locationName:@"摇杆实时移动"
                                          error:nil];
    }
    NSError *err = nil;
    if ([sim nudgeByEastMeters:eastMeters northMeters:northMeters speed:speedMPS course:courseDegrees error:&err]) {
        CLLocationCoordinate2D mc = self.gcjConvertEnabled ? [CoordTransform wgs84ToGcj02:sim.activeWGS84Coordinate] : sim.activeWGS84Coordinate;
        self.selectedMapCoord = mc;
        [self.mapView setCenterCoordinate:mc animated:NO];
        [self updateCoordinateDisplay];
        [self updateStatusBadge];
    }
}

- (void)exportCurrentRouteAsGPX {
    if (self.plannedRouteCoords.count < 2) {
        [self showBannerWithText:@"当前没有可导出的路线" accentColor:[GeminiTheme accentCoral]];
        return;
    }
    NSString *name = (self.activeRouteName.length > 0) ? self.activeRouteName : @"Mas_Route";
    NSString *gpx = [GPXRouteParser gpxStringFromMapCoordinates:self.plannedRouteCoords
                                                      routeName:name
                                             convertGCJ02ToWGS84:self.gcjConvertEnabled];
    NSString *safeFile = [[name stringByReplacingOccurrencesOfString:@"/" withString:@"_"]
                          stringByReplacingOccurrencesOfString:@" " withString:@"_"];
    NSString *outPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.gpx", safeFile]];
    [gpx writeToFile:outPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSURL *fileURL = [NSURL fileURLWithPath:outPath];
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[fileURL] applicationActivities:nil];
    [self presentViewController:share animated:YES completion:nil];
}

@end
