#import "GeminiModalSheets.h"
#import "GeminiUIKit.h"

#pragma mark - GeminiSheetOption

@implementation GeminiSheetOption

+ (instancetype)optionWithTitle:(NSString *)title
                       subtitle:(nullable NSString *)subtitle
                     symbolName:(nullable NSString *)symbolName
                    accentColor:(nullable UIColor *)accentColor
                       selected:(BOOL)selected {
    GeminiSheetOption *o = [[GeminiSheetOption alloc] init];
    o.title = title;
    o.subtitle = subtitle;
    o.symbolName = symbolName;
    o.accentColor = accentColor;
    o.selected = selected;
    return o;
}

@end

#pragma mark - GeminiOptionSheetViewController

@interface GeminiOptionSheetViewController ()
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) GeminiGlassView *sheetCard;
@end

@implementation GeminiOptionSheetViewController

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
    [self.dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissSheet)]];

    self.sheetCard = [[GeminiGlassView alloc] initWithCornerRadius:28.0 elevated:YES];
    [self.view addSubview:self.sheetCard];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 10.0;
    [self.sheetCard.contentView addSubview:root];

    // Grabber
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

    // Header
    UIStackView *header = [[UIStackView alloc] init];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;

    if (self.headerSymbol.length > 0) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:self.headerSymbol withConfiguration:cfg]];
        iv.tintColor = [GeminiTheme accentBlue];
        [iv.widthAnchor constraintEqualToConstant:20.0].active = YES;
        [header addArrangedSubview:iv];
    }

    UIStackView *tStack = [[UIStackView alloc] init];
    tStack.axis = UILayoutConstraintAxisVertical;
    tStack.spacing = 1.5;
    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = self.sheetTitle ?: @"请选择";
    tLbl.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    tLbl.textColor = [GeminiTheme textPrimaryColor];
    [tStack addArrangedSubview:tLbl];

    if (self.sheetSubtitle.length > 0) {
        UILabel *sLbl = [[UILabel alloc] init];
        sLbl.text = self.sheetSubtitle;
        sLbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
        sLbl.textColor = [GeminiTheme textSecondaryColor];
        sLbl.numberOfLines = 2;
        [tStack addArrangedSubview:sLbl];
    }
    [header addArrangedSubview:tStack];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:cCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [GeminiTheme textSecondaryColor];
    closeBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    closeBtn.layer.cornerRadius = 15.0;
    [closeBtn.widthAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
    [closeBtn gemini_enableSpringTapFeedback];
    [header addArrangedSubview:closeBtn];
    [root addArrangedSubview:header];

    // Scrollable options stack
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    scroll.showsVerticalScrollIndicator = NO;
    [root addArrangedSubview:scroll];

    UIStackView *listStack = [[UIStackView alloc] init];
    listStack.translatesAutoresizingMaskIntoConstraints = NO;
    listStack.axis = UILayoutConstraintAxisVertical;
    listStack.spacing = 8.0;
    [scroll addSubview:listStack];

    CGFloat totalContentHeight = 0.0;
    for (NSUInteger i = 0; i < self.options.count; i++) {
        GeminiSheetOption *opt = self.options[i];
        CGFloat rowH = (opt.subtitle.length > 0) ? 58.0 : 48.0;
        totalContentHeight += rowH + (i > 0 ? 8.0 : 0.0);
        UIButton *row = [self buildOptionRow:opt index:(NSInteger)i height:rowH];
        [listStack addArrangedSubview:row];
    }

    CGFloat maxH = MIN(totalContentHeight, 380.0);
    [scroll.heightAnchor constraintEqualToConstant:MAX(48.0, maxH)].active = YES;

    [NSLayoutConstraint activateConstraints:@[
        [listStack.topAnchor constraintEqualToAnchor:scroll.topAnchor],
        [listStack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor],
        [listStack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor],
        [listStack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor],
        [listStack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor],

        [self.sheetCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:12.0],
        [self.sheetCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-12.0],
        [self.sheetCard.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-8.0],

        [root.topAnchor constraintEqualToAnchor:self.sheetCard.contentView.topAnchor constant:10.0],
        [root.leadingAnchor constraintEqualToAnchor:self.sheetCard.contentView.leadingAnchor constant:15.0],
        [root.trailingAnchor constraintEqualToAnchor:self.sheetCard.contentView.trailingAnchor constant:-15.0],
        [root.bottomAnchor constraintEqualToAnchor:self.sheetCard.contentView.bottomAnchor constant:-16.0]
    ]];

    self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 240.0);
}

- (UIButton *)buildOptionRow:(GeminiSheetOption *)opt index:(NSInteger)index height:(CGFloat)height {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.tag = index;
    UIColor *accent = opt.destructive ? [GeminiTheme accentRose] : (opt.accentColor ?: [GeminiTheme accentBlue]);
    btn.backgroundColor = opt.selected ? [accent colorWithAlphaComponent:0.14] : [GeminiTheme innerSurfaceColor];
    btn.layer.cornerRadius = 16.0;
    btn.layer.cornerCurve = kCACornerCurveContinuous;
    btn.layer.borderWidth = opt.selected ? 0.8 : 0.5;
    btn.layer.borderColor = opt.selected ? [accent colorWithAlphaComponent:0.32].CGColor : [GeminiTheme borderHighlightColor].CGColor;
    [btn.heightAnchor constraintEqualToConstant:height].active = YES;
    [btn addTarget:self action:@selector(optionTapped:) forControlEvents:UIControlEventTouchUpInside];
    [btn gemini_enableSpringTapFeedback];

    UIView *iconBg = [[UIView alloc] init];
    iconBg.translatesAutoresizingMaskIntoConstraints = NO;
    iconBg.userInteractionEnabled = NO;
    iconBg.backgroundColor = [accent colorWithAlphaComponent:0.15];
    iconBg.layer.cornerRadius = 11.0;
    iconBg.layer.cornerCurve = kCACornerCurveContinuous;
    [btn addSubview:iconBg];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:14.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *iv = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(opt.symbolName ?: @"circle.fill") withConfiguration:cfg]];
    iv.translatesAutoresizingMaskIntoConstraints = NO;
    iv.tintColor = accent;
    iv.contentMode = UIViewContentModeScaleAspectFit;
    [iconBg addSubview:iv];

    UIStackView *textStack = [[UIStackView alloc] init];
    textStack.translatesAutoresizingMaskIntoConstraints = NO;
    textStack.userInteractionEnabled = NO;
    textStack.axis = UILayoutConstraintAxisVertical;
    textStack.spacing = 2.0;
    [btn addSubview:textStack];

    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = opt.title;
    tLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
    tLbl.textColor = opt.destructive ? [GeminiTheme accentRose] : [GeminiTheme textPrimaryColor];
    [textStack addArrangedSubview:tLbl];

    if (opt.subtitle.length > 0) {
        UILabel *sLbl = [[UILabel alloc] init];
        sLbl.text = opt.subtitle;
        sLbl.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
        sLbl.textColor = [GeminiTheme textSecondaryColor];
        [textStack addArrangedSubview:sLbl];
    }

    UIImageView *checkView = nil;
    if (opt.selected) {
        UIImageSymbolConfiguration *ckCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
        checkView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill" withConfiguration:ckCfg]];
        checkView.translatesAutoresizingMaskIntoConstraints = NO;
        checkView.tintColor = accent;
        [btn addSubview:checkView];
    }

    NSMutableArray<NSLayoutConstraint *> *cs = [NSMutableArray arrayWithArray:@[
        [iconBg.leadingAnchor constraintEqualToAnchor:btn.leadingAnchor constant:12.0],
        [iconBg.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
        [iconBg.widthAnchor constraintEqualToConstant:32.0],
        [iconBg.heightAnchor constraintEqualToConstant:32.0],

        [iv.centerXAnchor constraintEqualToAnchor:iconBg.centerXAnchor],
        [iv.centerYAnchor constraintEqualToAnchor:iconBg.centerYAnchor],

        [textStack.leadingAnchor constraintEqualToAnchor:iconBg.trailingAnchor constant:11.0],
        [textStack.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor]
    ]];

    if (checkView) {
        [cs addObjectsFromArray:@[
            [checkView.trailingAnchor constraintEqualToAnchor:btn.trailingAnchor constant:-13.0],
            [checkView.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
            [checkView.widthAnchor constraintEqualToConstant:20.0],
            [textStack.trailingAnchor constraintEqualToAnchor:checkView.leadingAnchor constant:-8.0]
        ]];
    } else {
        [cs addObject:[textStack.trailingAnchor constraintEqualToAnchor:btn.trailingAnchor constant:-13.0]];
    }
    [NSLayoutConstraint activateConstraints:cs];
    return btn;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.35 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
        self.sheetCard.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)optionTapped:(UIButton *)sender {
    NSInteger idx = sender.tag;
    void (^cb)(NSInteger) = self.onSelectIndex;
    [self dismissWithCompletion:^{
        if (cb) cb(idx);
    }];
}

- (void)dismissSheet {
    [self dismissWithCompletion:nil];
}

- (void)dismissWithCompletion:(nullable void (^)(void))completion {
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 220.0);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

@end

#pragma mark - GeminiLibraryItem & GeminiLibrarySheetViewController

@implementation GeminiLibraryItem
@end

@interface GeminiLibrarySheetViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) GeminiGlassView *sheetCard;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) NSMutableArray<GeminiLibraryItem *> *mutableItems;
@end

@implementation GeminiLibrarySheetViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        _accentColor = [GeminiTheme accentBlue];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.mutableItems = [NSMutableArray arrayWithArray:(self.items ?: @[])];

    self.dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.36];
    self.dimView.alpha = 0.0;
    [self.view addSubview:self.dimView];
    [self.dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissSheet)]];

    self.sheetCard = [[GeminiGlassView alloc] initWithCornerRadius:28.0 elevated:YES];
    [self.view addSubview:self.sheetCard];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 10.0;
    [self.sheetCard.contentView addSubview:root];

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

    UIStackView *header = [[UIStackView alloc] init];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;

    UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.0 weight:UIImageSymbolWeightSemibold];
    UIImageView *hIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:(self.headerSymbol ?: @"folder.fill") withConfiguration:symCfg]];
    hIcon.tintColor = self.accentColor;
    [hIcon.widthAnchor constraintEqualToConstant:20.0].active = YES;

    UIStackView *tStack = [[UIStackView alloc] init];
    tStack.axis = UILayoutConstraintAxisVertical;
    tStack.spacing = 1.5;
    UILabel *tLbl = [[UILabel alloc] init];
    tLbl.text = self.sheetTitle ?: @"列表";
    tLbl.font = [UIFont systemFontOfSize:16.5 weight:UIFontWeightBold];
    tLbl.textColor = [GeminiTheme textPrimaryColor];
    UILabel *sLbl = [[UILabel alloc] init];
    sLbl.text = self.sheetSubtitle ?: @"点击加载 · 左滑删除 · 点铅笔重命名";
    sLbl.font = [UIFont systemFontOfSize:11.5 weight:UIFontWeightRegular];
    sLbl.textColor = [GeminiTheme textSecondaryColor];
    [tStack addArrangedSubview:tLbl];
    [tStack addArrangedSubview:sLbl];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:cCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [GeminiTheme textSecondaryColor];
    closeBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    closeBtn.layer.cornerRadius = 15.0;
    [closeBtn.widthAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];

    [header addArrangedSubview:hIcon];
    [header addArrangedSubview:tStack];
    [header addArrangedSubview:closeBtn];
    [root addArrangedSubview:header];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.rowHeight = 62.0;
    CGFloat tableH = MIN(340.0, MAX(62.0, (CGFloat)self.mutableItems.count * 62.0));
    [self.tableView.heightAnchor constraintEqualToConstant:tableH].active = YES;
    [root addArrangedSubview:self.tableView];

    if (self.mutableItems.count > 0 && self.onClearAll) {
        UIButton *clearBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [clearBtn setTitle:@"清空全部记录" forState:UIControlStateNormal];
        UIImageSymbolConfiguration *trCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightSemibold];
        [clearBtn setImage:[UIImage systemImageNamed:@"trash" withConfiguration:trCfg] forState:UIControlStateNormal];
        clearBtn.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
        [clearBtn setTitleColor:[GeminiTheme accentRose] forState:UIControlStateNormal];
        clearBtn.tintColor = [GeminiTheme accentRose];
        clearBtn.backgroundColor = [[GeminiTheme accentRose] colorWithAlphaComponent:0.12];
        clearBtn.layer.cornerRadius = 14.0;
        clearBtn.layer.cornerCurve = kCACornerCurveContinuous;
        clearBtn.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
        [clearBtn.heightAnchor constraintEqualToConstant:40.0].active = YES;
        [clearBtn addTarget:self action:@selector(clearAllTapped) forControlEvents:UIControlEventTouchUpInside];
        [clearBtn gemini_enableSpringTapFeedback];
        [root addArrangedSubview:clearBtn];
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
    [UIView animateWithDuration:0.36 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.35 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
        self.sheetCard.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.mutableItems.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"GeminiLibCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:cid];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIView *card = [[UIView alloc] init];
        card.tag = 101;
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.backgroundColor = [GeminiTheme innerSurfaceColor];
        card.layer.cornerRadius = 15.0;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        [cell.contentView addSubview:card];

        UIImageView *iv = [[UIImageView alloc] init];
        iv.tag = 102;
        iv.translatesAutoresizingMaskIntoConstraints = NO;
        iv.contentMode = UIViewContentModeScaleAspectFit;
        [card addSubview:iv];

        UILabel *tLbl = [[UILabel alloc] init];
        tLbl.tag = 103;
        tLbl.translatesAutoresizingMaskIntoConstraints = NO;
        tLbl.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        tLbl.textColor = [GeminiTheme textPrimaryColor];
        [card addSubview:tLbl];

        UILabel *sLbl = [[UILabel alloc] init];
        sLbl.tag = 104;
        sLbl.translatesAutoresizingMaskIntoConstraints = NO;
        sLbl.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightRegular];
        sLbl.textColor = [GeminiTheme textSecondaryColor];
        [card addSubview:sLbl];

        UIButton *renameBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        renameBtn.tag = 105;
        renameBtn.translatesAutoresizingMaskIntoConstraints = NO;
        UIImageSymbolConfiguration *pCfg = [UIImageSymbolConfiguration configurationWithPointSize:13.0 weight:UIImageSymbolWeightSemibold];
        [renameBtn setImage:[UIImage systemImageNamed:@"pencil" withConfiguration:pCfg] forState:UIControlStateNormal];
        renameBtn.tintColor = [GeminiTheme textSecondaryColor];
        renameBtn.backgroundColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.10];
        renameBtn.layer.cornerRadius = 14.0;
        [renameBtn addTarget:self action:@selector(renameRowTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:renameBtn];

        [NSLayoutConstraint activateConstraints:@[
            [card.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:3.0],
            [card.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-3.0],
            [card.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
            [card.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],

            [iv.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:12.0],
            [iv.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
            [iv.widthAnchor constraintEqualToConstant:22.0],
            [iv.heightAnchor constraintEqualToConstant:22.0],

            [renameBtn.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-10.0],
            [renameBtn.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
            [renameBtn.widthAnchor constraintEqualToConstant:28.0],
            [renameBtn.heightAnchor constraintEqualToConstant:28.0],

            [tLbl.leadingAnchor constraintEqualToAnchor:iv.trailingAnchor constant:10.0],
            [tLbl.trailingAnchor constraintEqualToAnchor:renameBtn.leadingAnchor constant:-8.0],
            [tLbl.bottomAnchor constraintEqualToAnchor:card.centerYAnchor constant:-1.0],

            [sLbl.leadingAnchor constraintEqualToAnchor:tLbl.leadingAnchor],
            [sLbl.trailingAnchor constraintEqualToAnchor:tLbl.trailingAnchor],
            [sLbl.topAnchor constraintEqualToAnchor:card.centerYAnchor constant:2.0]
        ]];
    }

    GeminiLibraryItem *item = self.mutableItems[(NSUInteger)indexPath.row];
    UIView *card = [cell.contentView viewWithTag:101];
    UIImageView *iv = (UIImageView *)[card viewWithTag:102];
    UILabel *tLbl = (UILabel *)[card viewWithTag:103];
    UILabel *sLbl = (UILabel *)[card viewWithTag:104];
    UIButton *renameBtn = (UIButton *)[card viewWithTag:105];

    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15.0 weight:UIImageSymbolWeightSemibold];
    iv.image = [UIImage systemImageNamed:(item.symbolName ?: @"mappin.circle.fill") withConfiguration:cfg];
    iv.tintColor = self.accentColor;
    tLbl.text = item.title;
    sLbl.text = item.subtitle;
    renameBtn.accessibilityValue = [NSString stringWithFormat:@"%ld", (long)indexPath.row];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSInteger idx = indexPath.row;
    void (^cb)(NSInteger) = self.onSelectIndex;
    [self dismissWithCompletion:^{
        if (cb) cb(idx);
    }];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    __weak typeof(self) weakSelf = self;
    UIContextualAction *del = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除" handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
        if (!weakSelf) { completionHandler(NO); return; }
        NSInteger idx = indexPath.row;
        if (idx >= 0 && (NSUInteger)idx < weakSelf.mutableItems.count) {
            [weakSelf.mutableItems removeObjectAtIndex:(NSUInteger)idx];
            if (weakSelf.onDeleteIndex) weakSelf.onDeleteIndex(idx);
            [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
            completionHandler(YES);
            if (weakSelf.mutableItems.count == 0) {
                [weakSelf dismissSheet];
            }
        } else {
            completionHandler(NO);
        }
    }];
    del.backgroundColor = [GeminiTheme accentRose];
    UISwipeActionsConfiguration *cfg = [UISwipeActionsConfiguration configurationWithActions:@[del]];
    cfg.performsFirstActionWithFullSwipe = YES;
    return cfg;
}

- (void)renameRowTapped:(UIButton *)sender {
    NSInteger idx = [sender.accessibilityValue integerValue];
    if (idx < 0 || (NSUInteger)idx >= self.mutableItems.count) return;
    NSString *curName = self.mutableItems[(NSUInteger)idx].title;
    void (^cb)(NSInteger, NSString *) = self.onRenameIndex;
    [self dismissWithCompletion:^{
        if (cb) cb(idx, curName);
    }];
}

- (void)clearAllTapped {
    void (^cb)(void) = self.onClearAll;
    [self dismissWithCompletion:^{
        if (cb) cb();
    }];
}

- (void)dismissSheet {
    [self dismissWithCompletion:nil];
}

- (void)dismissWithCompletion:(nullable void (^)(void))completion {
    [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.sheetCard.transform = CGAffineTransformMakeTranslation(0, 220.0);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

@end

#pragma mark - GeminiInputFieldSpec & GeminiInputModalViewController

@implementation GeminiInputFieldSpec

+ (instancetype)fieldWithPlaceholder:(NSString *)placeholder
                         initialText:(nullable NSString *)initialText
                        keyboardType:(UIKeyboardType)keyboardType {
    GeminiInputFieldSpec *s = [[GeminiInputFieldSpec alloc] init];
    s.placeholder = placeholder;
    s.initialText = initialText;
    s.keyboardType = keyboardType;
    return s;
}

@end

@interface GeminiInputModalViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) GeminiGlassView *cardView;
@property (nonatomic, strong) NSMutableArray<UITextField *> *textFields;
@end

@implementation GeminiInputModalViewController

- (instancetype)init {
    self = [super init];
    if (self) {
        self.modalPresentationStyle = UIModalPresentationOverFullScreen;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
        _confirmTitle = @"确定";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.textFields = [NSMutableArray array];

    self.dimView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.40];
    self.dimView.alpha = 0.0;
    [self.view addSubview:self.dimView];
    [self.dimView addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissModal)]];

    self.cardView = [[GeminiGlassView alloc] initWithCornerRadius:26.0 elevated:YES];
    [self.view addSubview:self.cardView];

    UIStackView *root = [[UIStackView alloc] init];
    root.translatesAutoresizingMaskIntoConstraints = NO;
    root.axis = UILayoutConstraintAxisVertical;
    root.spacing = 11.0;
    [self.cardView.contentView addSubview:root];

    UIStackView *header = [[UIStackView alloc] init];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;

    if (self.headerSymbol.length > 0) {
        UIImageSymbolConfiguration *symCfg = [UIImageSymbolConfiguration configurationWithPointSize:16.5 weight:UIImageSymbolWeightSemibold];
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:self.headerSymbol withConfiguration:symCfg]];
        icon.tintColor = [GeminiTheme accentBlue];
        [icon.widthAnchor constraintEqualToConstant:22.0].active = YES;
        [header addArrangedSubview:icon];
    }

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.text = self.modalTitle ?: @"输入";
    titleLbl.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    [header addArrangedSubview:titleLbl];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *cCfg = [UIImageSymbolConfiguration configurationWithPointSize:12.0 weight:UIImageSymbolWeightBold];
    [closeBtn setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:cCfg] forState:UIControlStateNormal];
    closeBtn.tintColor = [GeminiTheme textSecondaryColor];
    closeBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
    closeBtn.layer.cornerRadius = 15.0;
    [closeBtn.widthAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn.heightAnchor constraintEqualToConstant:30.0].active = YES;
    [closeBtn addTarget:self action:@selector(dismissModal) forControlEvents:UIControlEventTouchUpInside];
    [header addArrangedSubview:closeBtn];
    [root addArrangedSubview:header];

    if (self.modalSubtitle.length > 0) {
        UILabel *subLbl = [[UILabel alloc] init];
        subLbl.text = self.modalSubtitle;
        subLbl.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightRegular];
        subLbl.textColor = [GeminiTheme textSecondaryColor];
        subLbl.numberOfLines = 3;
        [root addArrangedSubview:subLbl];
    }

    for (NSUInteger i = 0; i < self.fields.count; i++) {
        GeminiInputFieldSpec *spec = self.fields[i];
        UIView *box = [[UIView alloc] init];
        box.backgroundColor = [GeminiTheme innerSurfaceColor];
        box.layer.cornerRadius = 14.0;
        box.layer.cornerCurve = kCACornerCurveContinuous;
        box.layer.borderWidth = 0.75;
        box.layer.borderColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.24].CGColor;
        [box.heightAnchor constraintEqualToConstant:44.0].active = YES;

        UITextField *tf = [[UITextField alloc] init];
        tf.translatesAutoresizingMaskIntoConstraints = NO;
        tf.placeholder = spec.placeholder;
        tf.text = spec.initialText;
        tf.keyboardType = spec.keyboardType;
        tf.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightMedium];
        tf.textColor = [GeminiTheme textPrimaryColor];
        tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        tf.returnKeyType = (i == self.fields.count - 1) ? UIReturnKeyDone : UIReturnKeyNext;
        tf.delegate = self;
        [box addSubview:tf];
        [self.textFields addObject:tf];

        [NSLayoutConstraint activateConstraints:@[
            [tf.topAnchor constraintEqualToAnchor:box.topAnchor],
            [tf.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
            [tf.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:13.0],
            [tf.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-10.0]
        ]];
        [root addArrangedSubview:box];
    }

    if (self.quickPresets.count > 0) {
        UIStackView *presetRow = [[UIStackView alloc] init];
        presetRow.axis = UILayoutConstraintAxisHorizontal;
        presetRow.distribution = UIStackViewDistributionFillEqually;
        presetRow.spacing = 6.0;
        for (NSString *p in self.quickPresets) {
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
            [chip setTitle:p forState:UIControlStateNormal];
            chip.titleLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightSemibold];
            [chip setTitleColor:[GeminiTheme accentBlue] forState:UIControlStateNormal];
            chip.backgroundColor = [[GeminiTheme accentBlue] colorWithAlphaComponent:0.12];
            chip.layer.cornerRadius = 11.0;
            chip.layer.cornerCurve = kCACornerCurveContinuous;
            [chip.heightAnchor constraintEqualToConstant:32.0].active = YES;
            [chip addTarget:self action:@selector(presetTapped:) forControlEvents:UIControlEventTouchUpInside];
            [chip gemini_enableSpringTapFeedback];
            [presetRow addArrangedSubview:chip];
        }
        [root addArrangedSubview:presetRow];
    }

    UIStackView *btnRow = [[UIStackView alloc] init];
    btnRow.axis = UILayoutConstraintAxisHorizontal;
    btnRow.distribution = UIStackViewDistributionFillEqually;
    btnRow.spacing = 10.0;
    [btnRow.heightAnchor constraintEqualToConstant:45.0].active = YES;

    if (self.secondaryConfirmTitle.length > 0) {
        UIButton *secBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        [secBtn setTitle:self.secondaryConfirmTitle forState:UIControlStateNormal];
        secBtn.titleLabel.font = [UIFont systemFontOfSize:14.5 weight:UIFontWeightSemibold];
        [secBtn setTitleColor:[GeminiTheme textPrimaryColor] forState:UIControlStateNormal];
        secBtn.backgroundColor = [GeminiTheme innerSurfaceColor];
        secBtn.layer.cornerRadius = 15.0;
        secBtn.layer.cornerCurve = kCACornerCurveContinuous;
        [secBtn addTarget:self action:@selector(secondaryConfirmTapped) forControlEvents:UIControlEventTouchUpInside];
        [secBtn gemini_enableSpringTapFeedback];
        [btnRow addArrangedSubview:secBtn];
    }

    GeminiGradientButton *okBtn = [[GeminiGradientButton alloc] initWithFrame:CGRectZero];
    [okBtn setTitle:self.confirmTitle forState:UIControlStateNormal];
    okBtn.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    okBtn.layer.cornerRadius = 15.0;
    [okBtn addTarget:self action:@selector(confirmTapped) forControlEvents:UIControlEventTouchUpInside];
    [btnRow addArrangedSubview:okBtn];
    [root addArrangedSubview:btnRow];

    [NSLayoutConstraint activateConstraints:@[
        [self.cardView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
        [self.cardView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16.0],
        [self.cardView.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:(self.fields.count > 0 ? -46.0 : 0.0)],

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
    [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.38 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
        self.cardView.alpha = 1.0;
        self.cardView.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        if (self.textFields.count > 0) {
            [self.textFields.firstObject becomeFirstResponder];
        }
    }];
}

- (void)presetTapped:(UIButton *)sender {
    NSString *raw = sender.currentTitle ?: @"";
    NSString *digits = [[raw componentsSeparatedByCharactersInSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]] componentsJoinedByString:@""];
    if (self.textFields.count > 0) {
        self.textFields.firstObject.text = (digits.length > 0) ? digits : @"0";
    }
    [self confirmTapped];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    NSUInteger idx = [self.textFields indexOfObject:textField];
    if (idx != NSNotFound && idx + 1 < self.textFields.count) {
        [self.textFields[idx + 1] becomeFirstResponder];
    } else {
        [self confirmTapped];
    }
    return YES;
}

- (NSArray<NSString *> *)collectedValues {
    NSMutableArray<NSString *> *vals = [NSMutableArray arrayWithCapacity:self.textFields.count];
    for (UITextField *tf in self.textFields) {
        [vals addObject:(tf.text ?: @"")];
    }
    return [vals copy];
}

- (void)confirmTapped {
    NSArray<NSString *> *vals = [self collectedValues];
    [self.view endEditing:YES];
    void (^cb)(NSArray<NSString *> *) = self.onConfirm;
    [self dismissWithCompletion:^{
        if (cb) cb(vals);
    }];
}

- (void)secondaryConfirmTapped {
    NSArray<NSString *> *vals = [self collectedValues];
    [self.view endEditing:YES];
    void (^cb)(NSArray<NSString *> *) = self.onSecondaryConfirm;
    [self dismissWithCompletion:^{
        if (cb) cb(vals);
    }];
}

- (void)dismissModal {
    [self.view endEditing:YES];
    [self dismissWithCompletion:nil];
}

- (void)dismissWithCompletion:(nullable void (^)(void))completion {
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.cardView.alpha = 0.0;
        self.cardView.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        [self dismissViewControllerAnimated:NO completion:completion];
    }];
}

@end
