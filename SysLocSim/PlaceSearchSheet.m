#import "PlaceSearchSheet.h"
#import "GeminiUIKit.h"
#import "SimStorageManager.h"
#import "CoordTransform.h"

@interface PlaceSearchSheetViewController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UILabel *emptyLabel;
@property (nonatomic, strong) NSArray<MKMapItem *> *results;
@property (nonatomic, strong) NSArray<NSString *> *recentQueries;
@property (nonatomic, strong, nullable) MKLocalSearch *activeSearch;
@property (nonatomic, assign) uint64_t searchGen;
@end

@implementation PlaceSearchSheetViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [GeminiTheme sheetCanvasColor];
    self.recentQueries = [[SimStorageManager sharedManager] loadRecentSearches];
    self.results = @[];

    // 顶部抓手 + 标题栏
    UIView *handle = [[UIView alloc] init];
    handle.translatesAutoresizingMaskIntoConstraints = NO;
    handle.backgroundColor = [[GeminiTheme textSecondaryColor] colorWithAlphaComponent:0.28];
    handle.layer.cornerRadius = 2.5;
    [self.view addSubview:handle];

    UILabel *titleLbl = [[UILabel alloc] init];
    titleLbl.translatesAutoresizingMaskIntoConstraints = NO;
    titleLbl.text = @"地点与坐标搜索";
    titleLbl.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightBold];
    titleLbl.textColor = [GeminiTheme textPrimaryColor];
    [self.view addSubview:titleLbl];

    GeminiCircleIconButton *closeBtn = [[GeminiCircleIconButton alloc] initWithSymbolName:@"xmark" pointSize:13.0];
    [closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:closeBtn];

    // 白色大圆角搜索框卡片
    UIView *searchCard = [[UIView alloc] init];
    searchCard.translatesAutoresizingMaskIntoConstraints = NO;
    searchCard.backgroundColor = [GeminiTheme cardSurfaceColor];
    searchCard.layer.cornerRadius = 22.0;
    searchCard.layer.cornerCurve = kCACornerCurveContinuous;
    searchCard.layer.shadowColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.18 alpha:1.0].CGColor;
    searchCard.layer.shadowOpacity = 0.06;
    searchCard.layer.shadowRadius = 12.0;
    searchCard.layer.shadowOffset = CGSizeMake(0, 4);
    [self.view addSubview:searchCard];

    UIImageView *magIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    magIcon.translatesAutoresizingMaskIntoConstraints = NO;
    magIcon.tintColor = [GeminiTheme accentIndigo];
    [searchCard addSubview:magIcon];

    self.searchField = [[UITextField alloc] init];
    self.searchField.translatesAutoresizingMaskIntoConstraints = NO;
    self.searchField.placeholder = @"输入地名、学校、商圈，或 39.9087,116.3975";
    self.searchField.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    self.searchField.textColor = [GeminiTheme textPrimaryColor];
    self.searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.delegate = self;
    [self.searchField addTarget:self action:@selector(textChanged) forControlEvents:UIControlEventEditingChanged];
    [searchCard addSubview:self.searchField];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.hidesWhenStopped = YES;
    [searchCard addSubview:self.spinner];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.backgroundColor = [UIColor clearColor];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    [self.view addSubview:self.tableView];

    self.emptyLabel = [[UILabel alloc] init];
    self.emptyLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.emptyLabel.text = @"输入城市、公园、写字楼或直接粘贴经纬度即可搜索";
    self.emptyLabel.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightRegular];
    self.emptyLabel.textColor = [GeminiTheme textSecondaryColor];
    self.emptyLabel.textAlignment = NSTextAlignmentCenter;
    self.emptyLabel.numberOfLines = 0;
    self.emptyLabel.hidden = (self.recentQueries.count > 0);
    [self.view addSubview:self.emptyLabel];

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

        [searchCard.topAnchor constraintEqualToAnchor:titleLbl.bottomAnchor constant:14.0],
        [searchCard.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16.0],
        [searchCard.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16.0],
        [searchCard.heightAnchor constraintEqualToConstant:48.0],

        [magIcon.leadingAnchor constraintEqualToAnchor:searchCard.leadingAnchor constant:16.0],
        [magIcon.centerYAnchor constraintEqualToAnchor:searchCard.centerYAnchor],
        [magIcon.widthAnchor constraintEqualToConstant:18.0],
        [magIcon.heightAnchor constraintEqualToConstant:18.0],

        [self.searchField.leadingAnchor constraintEqualToAnchor:magIcon.trailingAnchor constant:10.0],
        [self.searchField.trailingAnchor constraintEqualToAnchor:self.spinner.leadingAnchor constant:-8.0],
        [self.searchField.topAnchor constraintEqualToAnchor:searchCard.topAnchor],
        [self.searchField.bottomAnchor constraintEqualToAnchor:searchCard.bottomAnchor],

        [self.spinner.trailingAnchor constraintEqualToAnchor:searchCard.trailingAnchor constant:-14.0],
        [self.spinner.centerYAnchor constraintEqualToAnchor:searchCard.centerYAnchor],

        [self.tableView.topAnchor constraintEqualToAnchor:searchCard.bottomAnchor constant:12.0],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],

        [self.emptyLabel.centerXAnchor constraintEqualToAnchor:self.tableView.centerXAnchor],
        [self.emptyLabel.topAnchor constraintEqualToAnchor:self.tableView.topAnchor constant:48.0],
        [self.emptyLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:36.0],
        [self.emptyLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-36.0]
    ]];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.searchField becomeFirstResponder];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)tryParseDirectCoordinate:(NSString *)text outCoord:(CLLocationCoordinate2D *)outCoord {
    NSString *clean = [[text stringByReplacingOccurrencesOfString:@"，" withString:@","]
                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSArray<NSString *> *parts = [clean componentsSeparatedByString:@","];
    if (parts.count != 2) return NO;
    NSScanner *s1 = [NSScanner scannerWithString:[parts[0] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    NSScanner *s2 = [NSScanner scannerWithString:[parts[1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
    double a = 0, b = 0;
    if (![s1 scanDouble:&a] || !s1.isAtEnd || ![s2 scanDouble:&b] || !s2.isAtEnd) return NO;
    CLLocationCoordinate2D c = CLLocationCoordinate2DMake(a, b);
    if (!CLLocationCoordinate2DIsValid(c) || (a == 0.0 && b == 0.0)) return NO;
    if (outCoord) *outCoord = c;
    return YES;
}

- (void)textChanged {
    NSString *q = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length == 0) {
        [self.activeSearch cancel];
        [self.spinner stopAnimating];
        self.results = @[];
        self.recentQueries = [[SimStorageManager sharedManager] loadRecentSearches];
        self.emptyLabel.hidden = (self.recentQueries.count > 0);
        [self.tableView reloadData];
        return;
    }

    CLLocationCoordinate2D direct;
    if ([self tryParseDirectCoordinate:q outCoord:&direct]) {
        [self.activeSearch cancel];
        [self.spinner stopAnimating];
        MKPlacemark *pm = [[MKPlacemark alloc] initWithCoordinate:direct];
        MKMapItem *item = [[MKMapItem alloc] initWithPlacemark:pm];
        item.name = [NSString stringWithFormat:@"直达坐标 %.5f, %.5f", direct.latitude, direct.longitude];
        self.results = @[item];
        self.emptyLabel.hidden = YES;
        [self.tableView reloadData];
        return;
    }

    self.searchGen++;
    uint64_t gen = self.searchGen;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!weakSelf || weakSelf.searchGen != gen) return;
        [weakSelf executeLocalSearchForQuery:q];
    });
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    NSString *q = [textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length > 0) {
        [self executeLocalSearchForQuery:q];
    }
    [textField resignFirstResponder];
    return YES;
}

- (void)executeLocalSearchForQuery:(NSString *)query {
    [self.activeSearch cancel];
    [self.spinner startAnimating];
    self.emptyLabel.hidden = YES;

    MKLocalSearchRequest *req = [[MKLocalSearchRequest alloc] init];
    req.naturalLanguageQuery = query;
    if (CLLocationCoordinate2DIsValid(self.searchRegion.center)) {
        req.region = self.searchRegion;
    }
    self.activeSearch = [[MKLocalSearch alloc] initWithRequest:req];
    __weak typeof(self) weakSelf = self;
    [self.activeSearch startWithCompletionHandler:^(MKLocalSearchResponse * _Nullable response, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!weakSelf) return;
            [weakSelf.spinner stopAnimating];
            weakSelf.results = response.mapItems ?: @[];
            weakSelf.emptyLabel.hidden = (weakSelf.results.count > 0);
            if (weakSelf.results.count == 0) {
                weakSelf.emptyLabel.text = @"未找到匹配地点，可尝试更具体的城市+地标名";
            }
            [weakSelf.tableView reloadData];
        });
    }];
}

#pragma mark - UITableViewDataSource & Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (self.searchField.text.length == 0) {
        return self.recentQueries.count;
    }
    return self.results.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return (self.searchField.text.length == 0) ? 56.0 : 78.0;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cid = @"SearchCardCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cid];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cid];
        cell.backgroundColor = [UIColor clearColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UIView *card = [[UIView alloc] init];
        card.tag = 100;
        card.translatesAutoresizingMaskIntoConstraints = NO;
        card.backgroundColor = [GeminiTheme cardSurfaceColor];
        card.layer.cornerRadius = 18.0;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        card.layer.shadowColor = [UIColor colorWithRed:0.06 green:0.08 blue:0.18 alpha:1.0].CGColor;
        card.layer.shadowOpacity = 0.05;
        card.layer.shadowRadius = 8.0;
        card.layer.shadowOffset = CGSizeMake(0, 3);
        [cell.contentView addSubview:card];

        UIImageView *icon = [[UIImageView alloc] init];
        icon.tag = 101;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.tintColor = [GeminiTheme accentIndigo];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        [card addSubview:icon];

        UILabel *title = [[UILabel alloc] init];
        title.tag = 102;
        title.translatesAutoresizingMaskIntoConstraints = NO;
        title.font = [UIFont systemFontOfSize:15.5 weight:UIFontWeightSemibold];
        title.textColor = [GeminiTheme textPrimaryColor];
        [card addSubview:title];

        UILabel *sub = [[UILabel alloc] init];
        sub.tag = 103;
        sub.translatesAutoresizingMaskIntoConstraints = NO;
        sub.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightRegular];
        sub.textColor = [GeminiTheme textSecondaryColor];
        [card addSubview:sub];

        UIButton *lockPill = [UIButton buttonWithType:UIButtonTypeSystem];
        lockPill.tag = 104;
        lockPill.translatesAutoresizingMaskIntoConstraints = NO;
        lockPill.backgroundColor = [GeminiTheme accentIndigo];
        [lockPill setTitle:@"定位" forState:UIControlStateNormal];
        [lockPill setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        lockPill.titleLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightBold];
        lockPill.layer.cornerRadius = 14.0;
        lockPill.layer.cornerCurve = kCACornerCurveContinuous;
        [lockPill addTarget:self action:@selector(lockRowButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:lockPill];

        [NSLayoutConstraint activateConstraints:@[
            [card.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:4.0],
            [card.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-4.0],
            [card.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:16.0],
            [card.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-16.0],

            [icon.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14.0],
            [icon.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:20.0],
            [icon.heightAnchor constraintEqualToConstant:20.0],

            [lockPill.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-12.0],
            [lockPill.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
            [lockPill.widthAnchor constraintEqualToConstant:58.0],
            [lockPill.heightAnchor constraintEqualToConstant:28.0],

            [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:12.0],
            [title.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12.0],
            [title.trailingAnchor constraintEqualToAnchor:lockPill.leadingAnchor constant:-10.0],

            [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:3.0],
            [sub.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
            [sub.trailingAnchor constraintEqualToAnchor:title.trailingAnchor]
        ]];
    }

    UIImageView *icon = [cell.contentView viewWithTag:101];
    UILabel *title = [cell.contentView viewWithTag:102];
    UILabel *sub = [cell.contentView viewWithTag:103];
    UIButton *lockPill = [cell.contentView viewWithTag:104];

    if (self.searchField.text.length == 0) {
        icon.image = [UIImage systemImageNamed:@"clock.arrow.circlepath"];
        title.text = self.recentQueries[indexPath.row];
        sub.text = @"点击重新搜索";
        lockPill.hidden = YES;
    } else {
        MKMapItem *item = self.results[indexPath.row];
        icon.image = [UIImage systemImageNamed:@"mappin.circle.fill"];
        title.text = item.name ?: @"未知地点";
        NSString *addr = item.placemark.title;
        if (addr.length == 0) {
            CLLocationCoordinate2D c = item.placemark.coordinate;
            addr = [NSString stringWithFormat:@"%.5f, %.5f", c.latitude, c.longitude];
        }
        sub.text = addr;
        lockPill.hidden = NO;
        lockPill.accessibilityLabel = [NSString stringWithFormat:@"%ld", (long)indexPath.row];
    }
    return cell;
}

- (void)lockRowButtonTapped:(UIButton *)sender {
    NSInteger idx = [sender.accessibilityLabel integerValue];
    if (idx < 0 || idx >= (NSInteger)self.results.count) return;
    [self finishWithMapItem:self.results[idx] lockImmediately:YES];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.searchField.text.length == 0) {
        NSString *q = self.recentQueries[indexPath.row];
        self.searchField.text = q;
        [self executeLocalSearchForQuery:q];
        return;
    }
    if (indexPath.row < (NSInteger)self.results.count) {
        [self finishWithMapItem:self.results[indexPath.row] lockImmediately:NO];
    }
}

- (void)finishWithMapItem:(MKMapItem *)item lockImmediately:(BOOL)lockNow {
    NSString *q = [self.searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (q.length > 0 && ![q containsString:@","]) {
        [[SimStorageManager sharedManager] addRecentSearch:q];
    }
    CLLocationCoordinate2D coord = item.placemark.coordinate;
    NSString *name = item.name ?: @"搜索地点";
    [self dismissViewControllerAnimated:YES completion:^{
        if (self.onSelectCoordinate) {
            self.onSelectCoordinate(coord, name, lockNow);
        }
    }];
}

@end
