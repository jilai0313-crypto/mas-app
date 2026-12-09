#import "FastTileMapView.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <math.h>

static const double kTileSize = 256.0;
static const double kMinZoom = 3.0;
static const double kMaxZoom = 18.5;

@interface FastTileMapView ()
@property (nonatomic, assign, readwrite) CLLocationCoordinate2D centerCoordinate;
@property (nonatomic, assign, readwrite) double zoomLevel;

@property (nonatomic, strong) UIView *tileContainer;
@property (nonatomic, strong) UIView *labelTileContainer;
@property (nonatomic, strong) CAShapeLayer *routeCasingLayer;
@property (nonatomic, strong) CAShapeLayer *routeLayer;
@property (nonatomic, strong) CAShapeLayer *actualTrailLayer;
@property (nonatomic, strong) UIView *markersContainer;

@property (nonatomic, strong) UIView *userHeadingBeamView;
@property (nonatomic, strong) UIView *userDotView;
@property (nonatomic, assign) double userHeadingDeg;
@property (nonatomic, assign) BOOL hasUserHeading;
@property (nonatomic, strong) UIView *selectedPinView;
@property (nonatomic, strong) UIView *movingHaloView;
@property (nonatomic, strong) UIView *movingDotView;

@property (nonatomic, assign) CLLocationCoordinate2D userGPSCoord;
@property (nonatomic, assign) BOOL hasUserGPS;
@property (nonatomic, assign) CLLocationCoordinate2D selectedPinCoord;
@property (nonatomic, assign) BOOL hasSelectedPin;
@property (nonatomic, assign) CLLocationCoordinate2D movingCoord;
@property (nonatomic, assign) BOOL hasMovingPin;
@property (nonatomic, copy, nullable) NSArray<NSValue *> *routeCoords;
@property (nonatomic, copy, nullable) NSArray<NSValue *> *actualTrailCoords;
@property (nonatomic, copy, nullable) NSArray<NSValue *> *waypointCoords;
@property (nonatomic, strong) NSMutableArray<UIView *> *waypointViews;

@property (nonatomic, strong) NSCache<NSString *, UIImage *> *tileCache;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIImageView *> *visibleBaseTiles;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIImageView *> *visibleLabelTiles;
@property (nonatomic, strong) NSMutableArray<UIImageView *> *tileReusePool;
@property (nonatomic, strong) NSMutableSet<NSString *> *inFlightKeys;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSURLSessionDataTask *> *inFlightTasks;
@property (nonatomic, assign) FastTileMapStyle preferredLightStyle;
@property (nonatomic, strong) NSURLSession *tileSession;
@property (nonatomic, copy) NSString *diskCacheDir;
@property (nonatomic, strong) dispatch_queue_t diskIOQueue;

// 手势与流畅相机动画状态
@property (nonatomic, assign) CGPoint panStartCenterPixel;
@property (nonatomic, assign) CGPoint inertiaVelocity; // points per second
@property (nonatomic, strong, nullable) CADisplayLink *displayLink;
@property (nonatomic, assign) CFTimeInterval lastLinkTimestamp;

@property (nonatomic, assign) BOOL isCameraAnimating;
@property (nonatomic, assign) CFTimeInterval camAnimStartTime;
@property (nonatomic, assign) CFTimeInterval camAnimDuration;
@property (nonatomic, assign) CLLocationCoordinate2D camStartCoord;
@property (nonatomic, assign) CLLocationCoordinate2D camTargetCoord;
@property (nonatomic, assign) double camStartZoom;
@property (nonatomic, assign) double camTargetZoom;

@property (nonatomic, assign) double pinchStartZoom;
@property (nonatomic, assign) CLLocationCoordinate2D pinchAnchorCoord;
@property (nonatomic, assign) CGPoint pinchAnchorScreenPt;

@property (nonatomic, assign) CGSize lastRenderedSize;
@property (nonatomic, assign) BOOL hasReportedNetworkError;
@property (nonatomic, assign) BOOL isRunnerHaloPulsing;
- (void)setAutoDarkMapEnabled:(BOOL)autoDarkMapEnabled {
    _autoDarkMapEnabled = autoDarkMapEnabled;
    if (autoDarkMapEnabled) {
        [self syncMapStyleWithCurrentTraitCollection];
    }
}

- (void)syncMapStyleWithCurrentTraitCollection {
    if (!self.autoDarkMapEnabled) return;
    if (self.mapStyle == FastTileMapStyleGaodeSatellite) return;
    if (@available(iOS 13.0, *)) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        if (isDark && self.mapStyle != FastTileMapStyleTencentDark) {
            self.preferredLightStyle = self.mapStyle;
            self.mapStyle = FastTileMapStyleTencentDark;
        } else if (!isDark && self.mapStyle == FastTileMapStyleTencentDark) {
            self.mapStyle = (self.preferredLightStyle != FastTileMapStyleTencentDark) ? self.preferredLightStyle : FastTileMapStyleGaodeHD;
        }
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self syncMapStyleWithCurrentTraitCollection];
        }
    }
}

@end

@implementation FastTileMapView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithRed:0.945 green:0.957 blue:0.976 alpha:1.0];
        self.clipsToBounds = YES;
        _centerCoordinate = CLLocationCoordinate2DMake(39.9087, 116.3975);
        _zoomLevel = 15.0;
        _mapStyle = FastTileMapStyleGaodeHD;

        _tileCache = [[NSCache alloc] init];
        _tileCache.countLimit = 520;
        _visibleBaseTiles = [NSMutableDictionary dictionary];
        _visibleLabelTiles = [NSMutableDictionary dictionary];
        _tileReusePool = [NSMutableArray array];
        _inFlightKeys = [NSMutableSet set];
        _inFlightTasks = [NSMutableDictionary dictionary];
        _preferredLightStyle = FastTileMapStyleGaodeHD;
        _waypointViews = [NSMutableArray array];

        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
        cfg.HTTPMaximumConnectionsPerHost = 10;
        cfg.timeoutIntervalForRequest = 12.0;
        cfg.HTTPAdditionalHeaders = @{
            @"User-Agent": @"Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148"
        };
        _tileSession = [NSURLSession sessionWithConfiguration:cfg];
        _diskIOQueue = dispatch_queue_create("com.research.syslocsim.tileDiskIO", DISPATCH_QUEUE_SERIAL);
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: @"/tmp";
        _diskCacheDir = [caches stringByAppendingPathComponent:@"SysLocSimMapTiles"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_diskCacheDir withIntermediateDirectories:YES attributes:nil error:nil];
        [self pruneDiskCacheIfNeeded];

        [self setupLayers];
        [self setupGestures];
    }
    return self;
}

- (void)dealloc {
    [self stopDisplayLink];
    [self.tileSession invalidateAndCancel];
}

- (void)setupLayers {
    self.tileContainer = [[UIView alloc] initWithFrame:self.bounds];
    self.tileContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.tileContainer.userInteractionEnabled = NO;
    [self addSubview:self.tileContainer];

    self.labelTileContainer = [[UIView alloc] initWithFrame:self.bounds];
    self.labelTileContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.labelTileContainer.userInteractionEnabled = NO;
    [self addSubview:self.labelTileContainer];

    // 基准参考跑道外描边（柔光衬底，确保卫星图与亮色图同样清晰）
    self.routeCasingLayer = [CAShapeLayer layer];
    self.routeCasingLayer.strokeColor = [[UIColor whiteColor] colorWithAlphaComponent:0.75].CGColor;
    self.routeCasingLayer.fillColor = [UIColor clearColor].CGColor;
    self.routeCasingLayer.lineWidth = 6.5;
    self.routeCasingLayer.lineCap = kCALineCapRound;
    self.routeCasingLayer.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:self.routeCasingLayer];

    // 基准参考跑道（Gemini 标志性极光蓝）
    self.routeLayer = [CAShapeLayer layer];
    self.routeLayer.strokeColor = [UIColor colorWithRed:0.259 green:0.522 blue:0.957 alpha:0.72].CGColor;
    self.routeLayer.fillColor = [UIColor clearColor].CGColor;
    self.routeLayer.lineWidth = 4.2;
    self.routeLayer.lineCap = kCALineCapRound;
    self.routeLayer.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:self.routeLayer];

    // 实际跑过的拟真变异轨迹（高亮暖橙红实线，直观展示每圈自然错开）
    self.actualTrailLayer = [CAShapeLayer layer];
    self.actualTrailLayer.strokeColor = [UIColor colorWithRed:0.976 green:0.420 blue:0.120 alpha:0.92].CGColor;
    self.actualTrailLayer.fillColor = [UIColor clearColor].CGColor;
    self.actualTrailLayer.lineWidth = 2.8;
    self.actualTrailLayer.lineCap = kCALineCapRound;
    self.actualTrailLayer.lineJoin = kCALineJoinRound;
    [self.layer addSublayer:self.actualTrailLayer];

    self.markersContainer = [[UIView alloc] initWithFrame:self.bounds];
    self.markersContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.markersContainer.userInteractionEnabled = NO;
    [self addSubview:self.markersContainer];

    // 半透明极光蓝扇形朝向光束
    self.userHeadingBeamView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 108.0, 108.0)];
    self.userHeadingBeamView.userInteractionEnabled = NO;
    self.userHeadingBeamView.hidden = YES;

    CAGradientLayer *grad = [CAGradientLayer layer];
    grad.frame = self.userHeadingBeamView.bounds;
    grad.type = kCAGradientLayerRadial;
    grad.startPoint = CGPointMake(0.5, 0.5);
    grad.endPoint = CGPointMake(1.0, 1.0);
    UIColor *beamBlue = [UIColor colorWithRed:0.259 green:0.522 blue:0.957 alpha:1.0];
    grad.colors = @[
        (id)[beamBlue colorWithAlphaComponent:0.50].CGColor,
        (id)[beamBlue colorWithAlphaComponent:0.18].CGColor,
        (id)[beamBlue colorWithAlphaComponent:0.0].CGColor
    ];
    grad.locations = @[@0.0, @0.52, @1.0];

    UIBezierPath *conePath = [UIBezierPath bezierPath];
    CGPoint cPt = CGPointMake(54.0, 54.0);
    [conePath moveToPoint:cPt];
    [conePath addArcWithCenter:cPt radius:54.0 startAngle:(-120.0 * M_PI / 180.0) endAngle:(-60.0 * M_PI / 180.0) clockwise:YES];
    [conePath closePath];

    CAShapeLayer *maskLayer = [CAShapeLayer layer];
    maskLayer.path = conePath.CGPath;
    grad.mask = maskLayer;
    [self.userHeadingBeamView.layer addSublayer:grad];
    [self.markersContainer addSubview:self.userHeadingBeamView];

    self.userDotView = [self makeDotWithSize:18.0 color:beamBlue borderWidth:3.5];
    self.userDotView.hidden = YES;
    [self.markersContainer addSubview:self.userDotView];

    self.selectedPinView = [self makeDotWithSize:18.0 color:[UIColor colorWithRed:0.420 green:0.400 blue:0.960 alpha:1.0] borderWidth:3.0];
    self.selectedPinView.hidden = YES;
    [self.markersContainer addSubview:self.selectedPinView];

    // 跑者实时位置呼吸光晕
    self.movingHaloView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 36.0, 36.0)];
    self.movingHaloView.backgroundColor = [[UIColor colorWithRed:0.976 green:0.451 blue:0.086 alpha:1.0] colorWithAlphaComponent:0.28];
    self.movingHaloView.layer.cornerRadius = 18.0;
    self.movingHaloView.hidden = YES;
    [self.markersContainer addSubview:self.movingHaloView];

    self.movingDotView = [self makeDotWithSize:18.0 color:[UIColor colorWithRed:0.976 green:0.451 blue:0.086 alpha:1.0] borderWidth:3.0];
    self.movingDotView.hidden = YES;
    [self.markersContainer addSubview:self.movingDotView];
}

- (UIView *)makeDotWithSize:(CGFloat)size color:(UIColor *)color borderWidth:(CGFloat)bw {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    v.backgroundColor = color;
    v.layer.cornerRadius = size * 0.5;
    v.layer.borderWidth = bw;
    v.layer.borderColor = [UIColor whiteColor].CGColor;
    v.layer.shadowColor = [UIColor blackColor].CGColor;
    v.layer.shadowOpacity = 0.28;
    v.layer.shadowRadius = 4.0;
    v.layer.shadowOffset = CGSizeMake(0, 1.5);
    v.layer.shadowPath = [UIBezierPath bezierPathWithOvalInRect:v.bounds].CGPath;
    return v;
}

- (void)updateRunnerHaloAnimation:(BOOL)active {
    if (active && !self.isRunnerHaloPulsing) {
        self.isRunnerHaloPulsing = YES;
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @0.82;
        scale.toValue = @1.45;
        CABasicAnimation *opacity = [CABasicAnimation animationWithKeyPath:@"opacity"];
        opacity.fromValue = @0.85;
        opacity.toValue = @0.12;
        CAAnimationGroup *grp = [CAAnimationGroup animation];
        grp.animations = @[scale, opacity];
        grp.duration = 1.4;
        grp.repeatCount = HUGE_VALF;
        grp.autoreverses = YES;
        grp.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        grp.removedOnCompletion = NO;
        [self.movingHaloView.layer addAnimation:grp forKey:@"runnerHaloPulse"];
    } else if (!active && self.isRunnerHaloPulsing) {
        self.isRunnerHaloPulsing = NO;
        [self.movingHaloView.layer removeAnimationForKey:@"runnerHaloPulse"];
    }
}

- (void)setupGestures {
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self addGestureRecognizer:pan];

    UIPinchGestureRecognizer *pinch = [[UIPinchGestureRecognizer alloc] initWithTarget:self action:@selector(handlePinch:)];
    [self addGestureRecognizer:pinch];

    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleDoubleTap:)];
    doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:doubleTap];

    UITapGestureRecognizer *singleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleSingleTap:)];
    [singleTap requireGestureRecognizerToFail:doubleTap];
    [self addGestureRecognizer:singleTap];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGSizeEqualToSize(self.bounds.size, self.lastRenderedSize)) {
        return;
    }
    self.lastRenderedSize = self.bounds.size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.routeCasingLayer.frame = self.bounds;
    self.routeLayer.frame = self.bounds;
    self.actualTrailLayer.frame = self.bounds;
    [CATransaction commit];
    [self renderAll];
}

#pragma mark - Web Mercator 投影计算（内联高性能版）

static inline CGPoint FastWorldPixelForCoord(CLLocationCoordinate2D coord, double worldSize) {
    double x = (coord.longitude + 180.0) / 360.0 * worldSize;
    double latClamped = fmax(-85.05112878, fmin(85.05112878, coord.latitude));
    double sinLat = sin(latClamped * (M_PI / 180.0));
    double y = (0.5 - log((1.0 + sinLat) / (1.0 - sinLat)) / (4.0 * M_PI)) * worldSize;
    return CGPointMake(x, y);
}

- (CGPoint)worldPixelForCoordinate:(CLLocationCoordinate2D)coord zoom:(double)zoom {
    return FastWorldPixelForCoord(coord, kTileSize * pow(2.0, zoom));
}

- (CLLocationCoordinate2D)coordinateForWorldPixel:(CGPoint)pixel zoom:(double)zoom {
    double worldSize = kTileSize * pow(2.0, zoom);
    double lon = (pixel.x / worldSize) * 360.0 - 180.0;
    double n = M_PI - 2.0 * M_PI * (pixel.y / worldSize);
    double lat = (180.0 / M_PI) * atan(0.5 * (exp(n) - exp(-n)));
    return CLLocationCoordinate2DMake(fmax(-85.0, fmin(85.0, lat)), fmax(-180.0, fmin(180.0, lon)));
}

- (CGPoint)screenPointForCoordinate:(CLLocationCoordinate2D)coord {
    double worldSize = kTileSize * pow(2.0, self.zoomLevel);
    CGPoint centerPx = FastWorldPixelForCoord(self.centerCoordinate, worldSize);
    CGPoint targetPx = FastWorldPixelForCoord(coord, worldSize);
    return CGPointMake(self.bounds.size.width * 0.5 + (targetPx.x - centerPx.x),
                       self.bounds.size.height * 0.5 + (targetPx.y - centerPx.y));
}

- (CLLocationCoordinate2D)coordinateForScreenPoint:(CGPoint)pt {
    double worldSize = kTileSize * pow(2.0, self.zoomLevel);
    CGPoint centerPx = FastWorldPixelForCoord(self.centerCoordinate, worldSize);
    CGPoint targetPx = CGPointMake(centerPx.x + (pt.x - self.bounds.size.width * 0.5),
                                   centerPx.y + (pt.y - self.bounds.size.height * 0.5));
    return [self coordinateForWorldPixel:targetPx zoom:self.zoomLevel];
}

- (MKCoordinateRegion)currentMKRegion {
    CLLocationCoordinate2D topLeft = [self coordinateForScreenPoint:CGPointZero];
    CLLocationCoordinate2D botRight = [self coordinateForScreenPoint:CGPointMake(self.bounds.size.width, self.bounds.size.height)];
    double latDelta = fabs(topLeft.latitude - botRight.latitude);
    double lonDelta = fabs(botRight.longitude - topLeft.longitude);
    return MKCoordinateRegionMake(self.centerCoordinate, MKCoordinateSpanMake(fmax(0.002, latDelta), fmax(0.002, lonDelta)));
}

#pragma mark - 公开控制方法（含丝滑相机缓动动画）

- (void)setMapStyle:(FastTileMapStyle)mapStyle {
    if (_mapStyle == mapStyle) return;
    _mapStyle = mapStyle;
    BOOL isDarkBg = (mapStyle == FastTileMapStyleGaodeSatellite || mapStyle == FastTileMapStyleTencentDark);
    self.backgroundColor = isDarkBg
        ? [UIColor colorWithRed:0.075 green:0.086 blue:0.114 alpha:1.0]
        : [UIColor colorWithRed:0.945 green:0.957 blue:0.976 alpha:1.0];
    [self clearVisibleTiles];
    [self renderAll];
}

- (void)setCenterCoordinate:(CLLocationCoordinate2D)coordinate zoomLevel:(double)zoom animated:(BOOL)animated {
    if (!CLLocationCoordinate2DIsValid(coordinate)) return;
    double targetZoom = fmax(kMinZoom, fmin(kMaxZoom, zoom));
    [self stopDisplayLink];

    if (animated && self.bounds.size.width > 1.0) {
        self.isCameraAnimating = YES;
        self.camStartCoord = self.centerCoordinate;
        self.camTargetCoord = coordinate;
        self.camStartZoom = self.zoomLevel;
        self.camTargetZoom = targetZoom;
        self.camAnimStartTime = CACurrentMediaTime();
        self.camAnimDuration = 0.36;
        [self ensureDisplayLinkRunning];
    } else {
        self.centerCoordinate = coordinate;
        self.zoomLevel = targetZoom;
        [self renderAll];
        if ([self.delegate respondsToSelector:@selector(tileMapViewDidChangeRegion:)]) {
            [self.delegate tileMapViewDidChangeRegion:self];
        }
    }
}

- (void)setCenterCoordinate:(CLLocationCoordinate2D)coordinate animated:(BOOL)animated {
    [self setCenterCoordinate:coordinate zoomLevel:self.zoomLevel animated:animated];
}

- (void)fitCoordinates:(NSArray<NSValue *> *)coordinates {
    if (coordinates.count < 2) return;
    double minLat = 90, maxLat = -90, minLon = 180, maxLon = -180;
    for (NSValue *v in coordinates) {
        CLLocationCoordinate2D c = [v MKCoordinateValue];
        if (c.latitude < minLat) minLat = c.latitude;
        if (c.latitude > maxLat) maxLat = c.latitude;
        if (c.longitude < minLon) minLon = c.longitude;
        if (c.longitude > maxLon) maxLon = c.longitude;
    }
    CLLocationCoordinate2D center = CLLocationCoordinate2DMake((minLat + maxLat) * 0.5, (minLon + maxLon) * 0.5);
    double span = fmax(maxLat - minLat, maxLon - minLon);
    double zoom = 16.0;
    if (span > 0.0001) {
        zoom = floor(log2(360.0 / (span * 2.5)));
        zoom = fmax(5.0, fmin(17.5, zoom));
    }
    [self setCenterCoordinate:center zoomLevel:zoom animated:YES];
}

- (void)setUserGPSCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid {
    self.userGPSCoord = coordinate;
    self.hasUserGPS = valid;
    [self renderMarkersAndRoute];
}

- (void)setUserHeadingDegrees:(double)headingDegrees valid:(BOOL)valid {
    self.userHeadingDeg = headingDegrees;
    self.hasUserHeading = valid;
    if (valid && self.hasUserGPS) {
        self.userHeadingBeamView.hidden = NO;
        self.userHeadingBeamView.center = [self screenPointForCoordinate:self.userGPSCoord];
        CGFloat rad = (CGFloat)(headingDegrees * M_PI / 180.0);
        [UIView animateWithDuration:0.16 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
            self.userHeadingBeamView.transform = CGAffineTransformMakeRotation(rad);
        } completion:nil];
    } else {
        self.userHeadingBeamView.hidden = YES;
    }
}

- (void)setSelectedPinCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid {
    self.selectedPinCoord = coordinate;
    self.hasSelectedPin = valid;
    [self renderMarkersAndRoute];
}

- (void)setMovingRunnerCoordinate:(CLLocationCoordinate2D)coordinate valid:(BOOL)valid {
    self.movingCoord = coordinate;
    self.hasMovingPin = valid;
    [self updateRunnerHaloAnimation:valid];
    [self renderMarkersAndRoute];
}

- (void)setRouteCoordinates:(nullable NSArray<NSValue *> *)coordinates {
    self.routeCoords = [coordinates copy];
    [self renderMarkersAndRoute];
}

- (void)setActualTrailCoordinates:(nullable NSArray<NSValue *> *)coordinates {
    self.actualTrailCoords = [coordinates copy];
    [self renderMarkersAndRoute];
}

- (void)updateRunnerCoordinate:(CLLocationCoordinate2D)runnerCoord
                       userGPS:(CLLocationCoordinate2D)gpsCoord
                       heading:(double)headingDegrees
                   actualTrail:(nullable NSArray<NSValue *> *)trail {
    self.movingCoord = runnerCoord;
    self.hasMovingPin = CLLocationCoordinate2DIsValid(runnerCoord);
    self.userGPSCoord = gpsCoord;
    self.hasUserGPS = CLLocationCoordinate2DIsValid(gpsCoord);
    self.userHeadingDeg = headingDegrees;
    self.hasUserHeading = (headingDegrees >= 0.0);
    self.actualTrailCoords = [trail copy];

    [self updateRunnerHaloAnimation:self.hasMovingPin];
    [self renderMarkersAndRoute];

    if (self.hasUserHeading && self.hasUserGPS) {
        CGFloat rad = (CGFloat)(headingDegrees * M_PI / 180.0);
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut animations:^{
            self.userHeadingBeamView.transform = CGAffineTransformMakeRotation(rad);
        } completion:nil];
    }
}

- (void)setWaypointCoordinates:(nullable NSArray<NSValue *> *)coordinates {
    self.waypointCoords = [coordinates copy];
    for (UIView *v in self.waypointViews) {
        [v removeFromSuperview];
    }
    [self.waypointViews removeAllObjects];
    if (coordinates.count > 0 && coordinates.count <= 30) {
        for (NSUInteger i = 0; i < coordinates.count; i++) {
            UIColor *c = (i == 0)
                ? [UIColor colorWithRed:0.063 green:0.725 blue:0.506 alpha:1.0]
                : [UIColor colorWithRed:0.259 green:0.522 blue:0.957 alpha:1.0];
            UIView *dot = [self makeDotWithSize:12.0 color:c borderWidth:2.0];
            [self.markersContainer addSubview:dot];
            [self.waypointViews addObject:dot];
        }
    }
    [self renderMarkersAndRoute];
}

#pragma mark - 统一 60/120Hz CADisplayLink 引擎（惯性滑行 + 相机缓动）

- (void)ensureDisplayLinkRunning {
    if (!self.displayLink) {
        self.lastLinkTimestamp = CACurrentMediaTime();
        self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(handleDisplayLinkTick:)];
        [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
}

- (void)stopDisplayLink {
    if (self.displayLink) {
        [self.displayLink invalidate];
        self.displayLink = nil;
    }
    self.isCameraAnimating = NO;
    self.inertiaVelocity = CGPointZero;
}

- (void)startInertiaWithVelocity:(CGPoint)velocity {
    [self stopDisplayLink];
    if (hypot(velocity.x, velocity.y) < 75.0) return;
    self.inertiaVelocity = velocity;
    [self ensureDisplayLinkRunning];
}

- (void)handleDisplayLinkTick:(CADisplayLink *)link {
    CFTimeInterval now = CACurrentMediaTime();
    double dt = fmin(0.05, fmax(0.001, now - self.lastLinkTimestamp));
    self.lastLinkTimestamp = now;

    if (self.isCameraAnimating) {
        double rawT = (now - self.camAnimStartTime) / fmax(0.05, self.camAnimDuration);
        double t = fmin(1.0, fmax(0.0, rawT));
        // Cubic ease-out
        double ease = 1.0 - pow(1.0 - t, 3.0);

        double lat = self.camStartCoord.latitude + (self.camTargetCoord.latitude - self.camStartCoord.latitude) * ease;
        double lon = self.camStartCoord.longitude + (self.camTargetCoord.longitude - self.camStartCoord.longitude) * ease;
        double z = self.camStartZoom + (self.camTargetZoom - self.camStartZoom) * ease;

        self.centerCoordinate = CLLocationCoordinate2DMake(lat, lon);
        self.zoomLevel = z;
        [self renderAll];
        if ([self.delegate respondsToSelector:@selector(tileMapViewDidChangeRegion:)]) {
            [self.delegate tileMapViewDidChangeRegion:self];
        }
        if (t >= 1.0) {
            [self stopDisplayLink];
        }
        return;
    }

    // 帧率无关指数阻尼惯性滑行（60Hz / 120Hz 手感完全一致）
    double decay = pow(0.018, dt);
    self.inertiaVelocity = CGPointMake(self.inertiaVelocity.x * decay, self.inertiaVelocity.y * decay);
    if (hypot(self.inertiaVelocity.x, self.inertiaVelocity.y) < 18.0) {
        [self stopDisplayLink];
        return;
    }
    CGPoint curPx = [self worldPixelForCoordinate:self.centerCoordinate zoom:self.zoomLevel];
    CGPoint nextPx = CGPointMake(curPx.x - self.inertiaVelocity.x * dt,
                                 curPx.y - self.inertiaVelocity.y * dt);
    self.centerCoordinate = [self coordinateForWorldPixel:nextPx zoom:self.zoomLevel];
    [self renderAll];
    if ([self.delegate respondsToSelector:@selector(tileMapViewDidChangeRegion:)]) {
        [self.delegate tileMapViewDidChangeRegion:self];
    }
}

#pragma mark - 手势响应（含双指焦点缩放 + 双击平滑放大）

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    if (pan.state == UIGestureRecognizerStateBegan) {
        [self stopDisplayLink];
        self.panStartCenterPixel = [self worldPixelForCoordinate:self.centerCoordinate zoom:self.zoomLevel];
    } else if (pan.state == UIGestureRecognizerStateChanged) {
        CGPoint t = [pan translationInView:self];
        CGPoint newCenterPx = CGPointMake(self.panStartCenterPixel.x - t.x, self.panStartCenterPixel.y - t.y);
        self.centerCoordinate = [self coordinateForWorldPixel:newCenterPx zoom:self.zoomLevel];
        [self renderAll];
        if ([self.delegate respondsToSelector:@selector(tileMapViewDidChangeRegion:)]) {
            [self.delegate tileMapViewDidChangeRegion:self];
        }
    } else if (pan.state == UIGestureRecognizerStateEnded) {
        CGPoint v = [pan velocityInView:self];
        [self startInertiaWithVelocity:v];
    }
}

- (void)handlePinch:(UIPinchGestureRecognizer *)pinch {
    if (pinch.state == UIGestureRecognizerStateBegan) {
        [self stopDisplayLink];
        self.pinchStartZoom = self.zoomLevel;
        self.pinchAnchorScreenPt = [pinch locationInView:self];
        self.pinchAnchorCoord = [self coordinateForScreenPoint:self.pinchAnchorScreenPt];
    } else if (pinch.state == UIGestureRecognizerStateChanged) {
        double nextZoom = fmax(kMinZoom, fmin(kMaxZoom, self.pinchStartZoom + log2(pinch.scale)));
        self.zoomLevel = nextZoom;

        // 以双指中心点为锚点缩放，跟手感接近原生 Apple/Google Maps
        CGPoint currentFocus = [pinch locationInView:self];
        double worldSize = kTileSize * pow(2.0, nextZoom);
        CGPoint anchorWorldPx = FastWorldPixelForCoord(self.pinchAnchorCoord, worldSize);
        CGPoint newCenterPx = CGPointMake(anchorWorldPx.x - (currentFocus.x - self.bounds.size.width * 0.5),
                                          anchorWorldPx.y - (currentFocus.y - self.bounds.size.height * 0.5));
        self.centerCoordinate = [self coordinateForWorldPixel:newCenterPx zoom:nextZoom];
        [self renderAll];
        if ([self.delegate respondsToSelector:@selector(tileMapViewDidChangeRegion:)]) {
            [self.delegate tileMapViewDidChangeRegion:self];
        }
    }
}

- (void)handleDoubleTap:(UITapGestureRecognizer *)tap {
    CGPoint pt = [tap locationInView:self];
    CLLocationCoordinate2D c = [self coordinateForScreenPoint:pt];
    [self setCenterCoordinate:c zoomLevel:fmin(kMaxZoom, self.zoomLevel + 1.15) animated:YES];
}

- (void)handleSingleTap:(UITapGestureRecognizer *)tap {
    CGPoint pt = [tap locationInView:self];
    CLLocationCoordinate2D c = [self coordinateForScreenPoint:pt];
    if ([self.delegate respondsToSelector:@selector(tileMapView:didTapCoordinate:)]) {
        [self.delegate tileMapView:self didTapCoordinate:c];
    }
}

#pragma mark - 1:1 Retina HiDPI 瓦片渲染（复用池 + 后台解码 + 淡入）

- (UIImageView *)dequeueTileImageViewWithFrame:(CGRect)frame {
    UIImageView *iv = self.tileReusePool.lastObject;
    if (iv) {
        [self.tileReusePool removeLastObject];
        iv.image = nil;
        iv.alpha = 1.0;
        iv.frame = frame;
    } else {
        iv = [[UIImageView alloc] initWithFrame:frame];
        iv.contentMode = UIViewContentModeScaleToFill;
        iv.layer.minificationFilter = kCAFilterTrilinear;
        iv.layer.magnificationFilter = kCAFilterTrilinear;
        iv.backgroundColor = [UIColor clearColor];
    }
    return iv;
}

- (void)recycleTileImageView:(UIImageView *)iv {
    [iv removeFromSuperview];
    iv.image = nil;
    if (self.tileReusePool.count < 64) {
        [self.tileReusePool addObject:iv];
    }
}

- (void)clearVisibleTiles {
    for (UIImageView *iv in self.visibleBaseTiles.allValues) [self recycleTileImageView:iv];
    [self.visibleBaseTiles removeAllObjects];
    for (UIImageView *iv in self.visibleLabelTiles.allValues) [self recycleTileImageView:iv];
    [self.visibleLabelTiles removeAllObjects];
}

- (void)renderAll {
    if (self.bounds.size.width < 1 || self.bounds.size.height < 1) return;
    [self renderTileLayerIsLabel:NO];
    if (self.mapStyle == FastTileMapStyleGaodeSatellite) {
        self.labelTileContainer.hidden = NO;
        [self renderTileLayerIsLabel:YES];
    } else {
        self.labelTileContainer.hidden = YES;
    }
    [self renderMarkersAndRoute];
}

- (NSString *)tagForCurrentStyleIsLabel:(BOOL)isLabel {
    if (isLabel) return @"gd_lbl";
    switch (self.mapStyle) {
        case FastTileMapStyleTencentStandard: return @"tx_std";
        case FastTileMapStyleTencentMinimal:  return @"tx_min";
        case FastTileMapStyleTencentDark:     return @"tx_drk";
        case FastTileMapStyleGaodeHD:         return @"gd_hd";
        case FastTileMapStyleGaodeSatellite:  return @"gd_sat";
    }
}

- (void)renderTileLayerIsLabel:(BOOL)isLabel {
    BOOL isNativeRetina512 = (self.mapStyle == FastTileMapStyleGaodeHD);
    double logicalTileZoom = isNativeRetina512 ? self.zoomLevel : (self.zoomLevel + 1.0);
    int z = MAX(3, MIN(18, (int)floor(logicalTileZoom)));
    double scale = pow(2.0, logicalTileZoom - z) * (isNativeRetina512 ? 1.0 : 0.5);
    double tileDrawSize = kTileSize * scale;
    int maxTileIdx = (1 << z) - 1;

    CGPoint centerPxAtZ = [self worldPixelForCoordinate:self.centerCoordinate zoom:z];
    double halfW = (self.bounds.size.width * 0.5) / scale;
    double halfH = (self.bounds.size.height * 0.5) / scale;

    int minX = MAX(0, (int)floor((centerPxAtZ.x - halfW) / kTileSize) - 1);
    int maxX = MIN(maxTileIdx, (int)floor((centerPxAtZ.x + halfW) / kTileSize) + 1);
    int minY = MAX(0, (int)floor((centerPxAtZ.y - halfH) / kTileSize) - 1);
    int maxY = MIN(maxTileIdx, (int)floor((centerPxAtZ.y + halfH) / kTileSize) + 1);

    NSMutableDictionary<NSString *, UIImageView *> *visibleDict = isLabel ? self.visibleLabelTiles : self.visibleBaseTiles;
    UIView *container = isLabel ? self.labelTileContainer : self.tileContainer;
    NSString *layerTag = [self tagForCurrentStyleIsLabel:isLabel];

    NSMutableSet<NSString *> *neededKeys = [NSMutableSet setWithCapacity:(NSUInteger)((maxX - minX + 1) * (maxY - minY + 1))];
    CGFloat halfBoundsW = self.bounds.size.width * 0.5;
    CGFloat halfBoundsH = self.bounds.size.height * 0.5;
    CGFloat drawDim = ceil(tileDrawSize) + 0.5;

    for (int tx = minX; tx <= maxX; tx++) {
        for (int ty = minY; ty <= maxY; ty++) {
            NSString *key = [NSString stringWithFormat:@"%@_%d_%d_%d", layerTag, z, tx, ty];
            [neededKeys addObject:key];

            CGFloat screenX = halfBoundsW + (tx * kTileSize - centerPxAtZ.x) * scale;
            CGFloat screenY = halfBoundsH + (ty * kTileSize - centerPxAtZ.y) * scale;
            CGRect tileFrame = CGRectMake(floor(screenX), floor(screenY), drawDim, drawDim);

            UIImageView *iv = visibleDict[key];
            if (!iv) {
                iv = [self dequeueTileImageViewWithFrame:tileFrame];
                [container addSubview:iv];
                visibleDict[key] = iv;

                UIImage *cached = [self.tileCache objectForKey:key];
                if (cached) {
                    iv.image = cached;
                } else {
                    [self fetchTileForKey:key layerTag:layerTag z:z x:tx y:ty];
                }
            } else {
                iv.frame = tileFrame;
            }
        }
    }

    NSArray<NSString *> *allKeys = [visibleDict.allKeys copy];
    for (NSString *k in allKeys) {
        if (![neededKeys containsObject:k]) {
            NSURLSessionDataTask *t = self.inFlightTasks[k];
            if (t) {
                [t cancel];
                [self.inFlightTasks removeObjectForKey:k];
                [self.inFlightKeys removeObject:k];
            }
            [self recycleTileImageView:visibleDict[k]];
            [visibleDict removeObjectForKey:k];
        }
    }
}

- (void)pruneDiskCacheIfNeeded {
    NSString *dir = self.diskCacheDir;
    dispatch_async(self.diskIOQueue, ^{
        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray<NSString *> *files = [fm contentsOfDirectoryAtPath:dir error:nil];
        if (files.count < 300) return;
        unsigned long long totalBytes = 0;
        NSMutableArray<NSDictionary *> *entries = [NSMutableArray arrayWithCapacity:files.count];
        for (NSString *fn in files) {
            NSString *full = [dir stringByAppendingPathComponent:fn];
            NSDictionary *attr = [fm attributesOfItemAtPath:full error:nil];
            unsigned long long sz = [attr fileSize];
            NSDate *mod = attr[NSFileModificationDate] ?: [NSDate distantPast];
            totalBytes += sz;
            [entries addObject:@{@"path": full, @"size": @(sz), @"date": mod}];
        }
        unsigned long long limit = 80ULL * 1024ULL * 1024ULL;
        if (totalBytes <= limit) return;
        [entries sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"date"] compare:b[@"date"]];
        }];
        for (NSDictionary *e in entries) {
            if (totalBytes <= limit * 0.75) break;
            [fm removeItemAtPath:e[@"path"] error:nil];
            totalBytes -= [e[@"size"] unsignedLongLongValue];
        }
    });
}

- (void)fetchTileForKey:(NSString *)key layerTag:(NSString *)layerTag z:(int)z x:(int)x y:(int)y {
    if ([self.inFlightKeys containsObject:key]) return;
    [self.inFlightKeys addObject:key];

    NSString *diskPath = [self.diskCacheDir stringByAppendingPathComponent:[key stringByAppendingString:@".tile"]];
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.diskIOQueue, ^{
        NSData *diskData = [NSData dataWithContentsOfFile:diskPath];
        if (diskData.length > 0) {
            UIImage *diskImg = [UIImage imageWithData:diskData];
            if (diskImg) {
                SEL prepSel = NSSelectorFromString(@"preparingForDisplay");
                if ([diskImg respondsToSelector:prepSel]) {
                    UIImage *decoded = ((UIImage *(*)(id, SEL))objc_msgSend)(diskImg, prepSel);
                    if (decoded) diskImg = decoded;
                }
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!weakSelf) return;
                    [weakSelf.inFlightKeys removeObject:key];
            [weakSelf.inFlightTasks removeObjectForKey:key];
                    [weakSelf.tileCache setObject:diskImg forKey:key];
                    UIImageView *iv = [layerTag isEqualToString:@"gd_lbl"] ? weakSelf.visibleLabelTiles[key] : weakSelf.visibleBaseTiles[key];
                    if (iv) {
                        iv.image = diskImg;
                    }
                });
                return;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!weakSelf) return;
            [weakSelf fetchTileFromNetworkForKey:key diskPath:diskPath layerTag:layerTag z:z x:x y:y];
        });
    });
}

- (void)fetchTileFromNetworkForKey:(NSString *)key diskPath:(NSString *)diskPath layerTag:(NSString *)layerTag z:(int)z x:(int)x y:(int)y {

    int srv03 = (x + y) & 3;
    int srv14 = srv03 + 1;
    int tmsY = (1 << z) - 1 - y;
    NSString *urlStr = nil;

    if ([layerTag isEqualToString:@"tx_std"]) {
        urlStr = [NSString stringWithFormat:@"https://rt%d.map.gtimg.com/tile?z=%d&x=%d&y=%d&styleid=0&version=297", srv03, z, x, tmsY];
    } else if ([layerTag isEqualToString:@"tx_min"]) {
        urlStr = [NSString stringWithFormat:@"https://rt%d.map.gtimg.com/tile?z=%d&x=%d&y=%d&styleid=3&version=297", srv03, z, x, tmsY];
    } else if ([layerTag isEqualToString:@"tx_drk"]) {
        urlStr = [NSString stringWithFormat:@"https://rt%d.map.gtimg.com/tile?z=%d&x=%d&y=%d&styleid=4&version=297", srv03, z, x, tmsY];
    } else if ([layerTag isEqualToString:@"gd_sat"]) {
        urlStr = [NSString stringWithFormat:@"https://webst0%d.is.autonavi.com/appmaptile?style=6&x=%d&y=%d&z=%d", srv14, x, y, z];
    } else if ([layerTag isEqualToString:@"gd_lbl"]) {
        urlStr = [NSString stringWithFormat:@"https://wprd0%d.is.autonavi.com/appmaptile?x=%d&y=%d&z=%d&lang=zh_cn&size=1&scl=1&scale=2&style=8", srv14, x, y, z];
    } else {
        urlStr = [NSString stringWithFormat:@"https://wprd0%d.is.autonavi.com/appmaptile?x=%d&y=%d&z=%d&lang=zh_cn&size=1&scl=1&scale=2&style=7", srv14, x, y, z];
    }

    NSURL *url = [NSURL URLWithString:urlStr];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [self.tileSession dataTaskWithURL:url completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        UIImage *img = (data.length > 0) ? [UIImage imageWithData:data] : nil;
        if (img && data.length > 0 && weakSelf) {
            NSData *toWrite = data;
            dispatch_async(weakSelf.diskIOQueue, ^{
                [toWrite writeToFile:diskPath atomically:YES];
            });
        }
        if (img) {
            SEL prepSel = NSSelectorFromString(@"preparingForDisplay");
            if ([img respondsToSelector:prepSel]) {
                UIImage *decoded = ((UIImage *(*)(id, SEL))objc_msgSend)(img, prepSel);
                if (decoded) img = decoded;
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!weakSelf) return;
            [weakSelf.inFlightKeys removeObject:key];
            [weakSelf.inFlightTasks removeObjectForKey:key];
            if (img) {
                [weakSelf.tileCache setObject:img forKey:key];
                UIImageView *iv = [layerTag isEqualToString:@"gd_lbl"] ? weakSelf.visibleLabelTiles[key] : weakSelf.visibleBaseTiles[key];
                if (iv) {
                    iv.alpha = 0.0;
                    iv.image = img;
                    [UIView animateWithDuration:0.14 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
                        iv.alpha = 1.0;
                    } completion:nil];
                }
            } else if (error && error.code != NSURLErrorCancelled && !weakSelf.hasReportedNetworkError) {
                weakSelf.hasReportedNetworkError = YES;
                if ([weakSelf.delegate respondsToSelector:@selector(tileMapView:didFailTileNetworkWithError:)]) {
                    [weakSelf.delegate tileMapView:weakSelf didFailTileNetworkWithError:error];
                }
            }
        });
    }];
    self.inFlightTasks[key] = task;
    [task resume];
}

#pragma mark - 高性能矢量路线与标记点渲染（预计算中心 + 亚像素抽稀）

- (CGPathRef)newOptimizedPathForCoordinates:(NSArray<NSValue *> *)coords
                                  worldSize:(double)worldSize
                                   centerPx:(CGPoint)centerPx
                                 halfBounds:(CGPoint)halfBounds {
    CGMutablePathRef path = CGPathCreateMutable();
    BOOL hasLast = NO;
    CGPoint lastPt = CGPointZero;
    NSUInteger count = coords.count;

    for (NSUInteger i = 0; i < count; i++) {
        CGPoint px = FastWorldPixelForCoord([coords[i] MKCoordinateValue], worldSize);
        CGPoint pt = CGPointMake(halfBounds.x + (px.x - centerPx.x),
                                 halfBounds.y + (px.y - centerPx.y));
        if (!hasLast) {
            CGPathMoveToPoint(path, NULL, pt.x, pt.y);
            lastPt = pt;
            hasLast = YES;
        } else {
            CGFloat dx = pt.x - lastPt.x;
            CGFloat dy = pt.y - lastPt.y;
            if (i == count - 1 || (dx * dx + dy * dy) >= 2.25) {
                CGPathAddLineToPoint(path, NULL, pt.x, pt.y);
                lastPt = pt;
            }
        }
    }
    return path;
}

- (void)renderMarkersAndRoute {
    double worldSize = kTileSize * pow(2.0, self.zoomLevel);
    CGPoint centerPx = FastWorldPixelForCoord(self.centerCoordinate, worldSize);
    CGPoint halfBounds = CGPointMake(self.bounds.size.width * 0.5, self.bounds.size.height * 0.5);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (self.routeCoords.count >= 2) {
        CGPathRef p = [self newOptimizedPathForCoordinates:self.routeCoords worldSize:worldSize centerPx:centerPx halfBounds:halfBounds];
        self.routeCasingLayer.path = p;
        self.routeLayer.path = p;
        CGPathRelease(p);
    } else {
        self.routeCasingLayer.path = NULL;
        self.routeLayer.path = NULL;
    }

    if (self.actualTrailCoords.count >= 2) {
        CGPathRef tp = [self newOptimizedPathForCoordinates:self.actualTrailCoords worldSize:worldSize centerPx:centerPx halfBounds:halfBounds];
        self.actualTrailLayer.path = tp;
        CGPathRelease(tp);
    } else {
        self.actualTrailLayer.path = NULL;
    }
    [CATransaction commit];

    for (NSUInteger i = 0; i < self.waypointViews.count && i < self.waypointCoords.count; i++) {
        CGPoint px = FastWorldPixelForCoord([self.waypointCoords[i] MKCoordinateValue], worldSize);
        self.waypointViews[i].center = CGPointMake(halfBounds.x + (px.x - centerPx.x), halfBounds.y + (px.y - centerPx.y));
    }

    self.userDotView.hidden = !self.hasUserGPS;
    self.userHeadingBeamView.hidden = !(self.hasUserGPS && self.hasUserHeading);
    if (self.hasUserGPS) {
        CGPoint px = FastWorldPixelForCoord(self.userGPSCoord, worldSize);
        CGPoint userPt = CGPointMake(halfBounds.x + (px.x - centerPx.x), halfBounds.y + (px.y - centerPx.y));
        self.userDotView.center = userPt;
        self.userHeadingBeamView.center = userPt;
    }
    self.selectedPinView.hidden = !self.hasSelectedPin;
    if (self.hasSelectedPin) {
        CGPoint px = FastWorldPixelForCoord(self.selectedPinCoord, worldSize);
        self.selectedPinView.center = CGPointMake(halfBounds.x + (px.x - centerPx.x), halfBounds.y + (px.y - centerPx.y));
    }
    self.movingDotView.hidden = !self.hasMovingPin;
    self.movingHaloView.hidden = !self.hasMovingPin;
    if (self.hasMovingPin) {
        CGPoint px = FastWorldPixelForCoord(self.movingCoord, worldSize);
        CGPoint mPt = CGPointMake(halfBounds.x + (px.x - centerPx.x), halfBounds.y + (px.y - centerPx.y));
        self.movingDotView.center = mPt;
        self.movingHaloView.center = mPt;
    }
}

- (void)setAutoDarkMapEnabled:(BOOL)autoDarkMapEnabled {
    _autoDarkMapEnabled = autoDarkMapEnabled;
    if (autoDarkMapEnabled) {
        [self syncMapStyleWithCurrentTraitCollection];
    }
}

- (void)syncMapStyleWithCurrentTraitCollection {
    if (!self.autoDarkMapEnabled) return;
    if (self.mapStyle == FastTileMapStyleGaodeSatellite) return;
    if (@available(iOS 13.0, *)) {
        BOOL isDark = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark);
        if (isDark && self.mapStyle != FastTileMapStyleTencentDark) {
            self.preferredLightStyle = self.mapStyle;
            self.mapStyle = FastTileMapStyleTencentDark;
        } else if (!isDark && self.mapStyle == FastTileMapStyleTencentDark) {
            self.mapStyle = (self.preferredLightStyle != FastTileMapStyleTencentDark) ? self.preferredLightStyle : FastTileMapStyleGaodeHD;
        }
    }
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self syncMapStyleWithCurrentTraitCollection];
        }
    }
}

@end
