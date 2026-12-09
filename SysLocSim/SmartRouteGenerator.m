#import "SmartRouteGenerator.h"
#import <math.h>

@implementation SmartRouteResult
@end

typedef NS_ENUM(NSInteger, SmartRouteShape) {
    SmartRouteShapeRoadLoop = 0,     // 默认：沿真实道路环线（含里程闭环校准）
    SmartRouteShapeTrack400m = 1,    // 400m 标准操场 + 自动算圈数 + 朝向解析
    SmartRouteShapeOutAndBack = 2,   // 折返 / 往返 / 直线
    SmartRouteShapeHeart = 3,        // 爱心轨迹
    SmartRouteShapeFigureEight = 4   // 8 字形环线
};

@implementation SmartRouteGenerator

static inline CLLocationCoordinate2D OffsetMetersFromCenter(CLLocationCoordinate2D center, double eastMeters, double northMeters) {
    double dLat = northMeters / 111320.0;
    double cosLat = fmax(0.2, cos(center.latitude * M_PI / 180.0));
    double dLon = eastMeters / (111320.0 * cosLat);
    return CLLocationCoordinate2DMake(center.latitude + dLat, center.longitude + dLon);
}

static double PathLengthMeters(NSArray<NSValue *> *coords) {
    if (coords.count < 2) return 0.0;
    double total = 0.0;
    CLLocation *prev = nil;
    for (NSValue *v in coords) {
        CLLocationCoordinate2D c = [v MKCoordinateValue];
        CLLocation *cur = [[CLLocation alloc] initWithLatitude:c.latitude longitude:c.longitude];
        if (prev) total += [cur distanceFromLocation:prev];
        prev = cur;
    }
    return total;
}

static NSArray<NSValue *> *ScaleLoopToTargetMeters(NSArray<NSValue *> *rawOffsets, CLLocationCoordinate2D center, double targetMeters) {
    if (rawOffsets.count < 3) return @[];
    double rawLen = 0.0;
    for (NSUInteger i = 1; i < rawOffsets.count; i++) {
        CGPoint a = [rawOffsets[i - 1] CGPointValue];
        CGPoint b = [rawOffsets[i] CGPointValue];
        rawLen += hypot(b.x - a.x, b.y - a.y);
    }
    if (rawLen < 1e-6) return @[];
    double scale = targetMeters / rawLen;
    NSMutableArray<NSValue *> *coords = [NSMutableArray arrayWithCapacity:rawOffsets.count];
    for (NSValue *v in rawOffsets) {
        CGPoint p = [v CGPointValue];
        CLLocationCoordinate2D c = OffsetMetersFromCenter(center, p.x * scale, p.y * scale);
        [coords addObject:[NSValue valueWithMKCoordinate:c]];
    }
    return [coords copy];
}

+ (NSArray<NSValue *> *)generateOrganicLoopAround:(CLLocationCoordinate2D)center targetMeters:(double)targetMeters {
    NSInteger n = 120;
    double p1 = ((double)arc4random_uniform(628)) / 100.0;
    double p2 = ((double)arc4random_uniform(628)) / 100.0;
    double p3 = ((double)arc4random_uniform(628)) / 100.0;
    NSMutableArray<NSValue *> *pts = [NSMutableArray arrayWithCapacity:(NSUInteger)(n + 1)];
    for (NSInteger i = 0; i <= n; i++) {
        double theta = (2.0 * M_PI * (double)i) / (double)n;
        double r = 1.0 + 0.16 * sin(2.0 * theta + p1) + 0.09 * cos(3.0 * theta + p2) + 0.05 * sin(4.0 * theta + p3);
        [pts addObject:[NSValue valueWithCGPoint:CGPointMake(r * cos(theta), r * sin(theta))]];
    }
    return ScaleLoopToTargetMeters(pts, center, targetMeters);
}

+ (NSArray<NSValue *> *)generateHeartLoopAround:(CLLocationCoordinate2D)center targetMeters:(double)targetMeters {
    NSInteger n = 140;
    NSMutableArray<NSValue *> *pts = [NSMutableArray arrayWithCapacity:(NSUInteger)(n + 1)];
    for (NSInteger i = 0; i <= n; i++) {
        double t = (2.0 * M_PI * (double)i) / (double)n;
        double x = 16.0 * pow(sin(t), 3.0);
        double y = 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t);
        [pts addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
    return ScaleLoopToTargetMeters(pts, center, targetMeters);
}

+ (NSArray<NSValue *> *)generateFigureEightAround:(CLLocationCoordinate2D)center targetMeters:(double)targetMeters {
    NSInteger n = 140;
    NSMutableArray<NSValue *> *pts = [NSMutableArray arrayWithCapacity:(NSUInteger)(n + 1)];
    for (NSInteger i = 0; i <= n; i++) {
        double t = (2.0 * M_PI * (double)i) / (double)n;
        double x = sin(t);
        double y = sin(t) * cos(t) * 1.45;
        [pts addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
    return ScaleLoopToTargetMeters(pts, center, targetMeters);
}

+ (double)parseDoubleAfterRegex:(NSString *)pattern inText:(NSString *)text {
    NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [rx firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m && m.numberOfRanges >= 2) {
        NSString *s = [text substringWithRange:[m rangeAtIndex:1]];
        return [s doubleValue];
    }
    return -1.0;
}

+ (double)parseTrackBearingDegreesFromText:(NSString *)text {
    double explicitDeg = [self parseDoubleAfterRegex:@"(-?\\d+(?:\\.\\d+)?)\\s*(?:度|°)" inText:text];
    if (explicitDeg >= -360.0 && explicitDeg <= 360.0 && ([text containsString:@"度"] || [text containsString:@"°"])) {
        return explicitDeg;
    }
    if ([text containsString:@"东西"]) return 90.0;
    if ([text containsString:@"东北"] || [text containsString:@"西南"]) return 45.0;
    if ([text containsString:@"西北"] || [text containsString:@"东南"]) return -45.0;
    return 0.0; // 默认南北向
}

+ (nullable NSString *)extractDestinationFromText:(NSString *)text {
    NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"(?:从这里)?(?:去|到|前往|导航到|跑到|走到|骑到)([^，,。\\.\\s]{2,20})" options:0 error:nil];
    NSTextCheckingResult *m = [rx firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m && m.numberOfRanges >= 2) {
        NSString *cand = [text substringWithRange:[m rangeAtIndex:1]];
        if (![cand containsString:@"公里"] && ![cand containsString:@"米"] && ![cand.lowercaseString containsString:@"km"] && ![cand containsString:@"圈"]) {
            return cand;
        }
    }
    return nil;
}

+ (double)parseDirectionRadiansFromText:(NSString *)text hasDirection:(BOOL *)hasDir {
    *hasDir = YES;
    if ([text containsString:@"东北"]) return M_PI * 0.25;
    if ([text containsString:@"东南"]) return -M_PI * 0.25;
    if ([text containsString:@"西北"]) return M_PI * 0.75;
    if ([text containsString:@"西南"]) return -M_PI * 0.75;
    if ([text containsString:@"北"]) return M_PI * 0.5;
    if ([text containsString:@"南"]) return -M_PI * 0.5;
    if ([text containsString:@"东"]) return 0.0;
    if ([text containsString:@"西"]) return M_PI;
    *hasDir = NO;
    return ((double)arc4random_uniform(628)) / 100.0;
}

+ (void)routeRoadWaypoints:(NSArray<NSValue *> *)waypoints
             transportType:(MKDirectionsTransportType)transportType
                completion:(void (^)(NSArray<NSValue *> * _Nullable merged))completion {
    if (waypoints.count < 2) {
        completion(nil);
        return;
    }
    NSUInteger segCount = waypoints.count - 1;
    NSMutableArray *segResults = [NSMutableArray arrayWithCapacity:segCount];
    for (NSUInteger i = 0; i < segCount; i++) [segResults addObject:@[]];

    __block NSInteger successCount = 0;
    dispatch_group_t group = dispatch_group_create();

    for (NSUInteger i = 0; i < segCount; i++) {
        CLLocationCoordinate2D c1 = [waypoints[i] MKCoordinateValue];
        CLLocationCoordinate2D c2 = [waypoints[i + 1] MKCoordinateValue];
        MKDirectionsRequest *req = [[MKDirectionsRequest alloc] init];
        req.source = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c1]];
        req.destination = [[MKMapItem alloc] initWithPlacemark:[[MKPlacemark alloc] initWithCoordinate:c2]];
        req.transportType = transportType;

        dispatch_group_enter(group);
        MKDirections *dir = [[MKDirections alloc] initWithRequest:req];
        [dir calculateDirectionsWithCompletionHandler:^(MKDirectionsResponse * _Nullable response, NSError * _Nullable error) {
            MKRoute *route = response.routes.firstObject;
            if (route && route.polyline.pointCount >= 2) {
                NSUInteger cnt = route.polyline.pointCount;
                CLLocationCoordinate2D *buf = malloc(sizeof(CLLocationCoordinate2D) * cnt);
                [route.polyline getCoordinates:buf range:NSMakeRange(0, cnt)];
                NSMutableArray<NSValue *> *pts = [NSMutableArray arrayWithCapacity:cnt];
                for (NSUInteger k = 0; k < cnt; k++) {
                    [pts addObject:[NSValue valueWithMKCoordinate:buf[k]]];
                }
                free(buf);
                segResults[i] = pts;
                successCount += 1;
            } else {
                segResults[i] = @[[NSValue valueWithMKCoordinate:c1], [NSValue valueWithMKCoordinate:c2]];
            }
            dispatch_group_leave(group);
        }];
    }

    dispatch_group_notify(group, dispatch_get_main_queue(), ^{
        if (successCount == 0) {
            completion(nil);
            return;
        }
        NSMutableArray<NSValue *> *merged = [NSMutableArray array];
        for (NSArray<NSValue *> *seg in segResults) {
            for (NSUInteger k = 0; k < seg.count; k++) {
                if (merged.count > 0 && k == 0) continue;
                [merged addObject:seg[k]];
            }
        }
        completion(merged.count >= 2 ? [merged copy] : nil);
    });
}

+ (NSArray<NSValue *> *)loopWaypointsForCenter:(CLLocationCoordinate2D)center radius:(double)radius dirRad:(double)dirRad {
    CLLocationCoordinate2D p1 = OffsetMetersFromCenter(center, radius * 1.15 * cos(dirRad), radius * 1.15 * sin(dirRad));
    CLLocationCoordinate2D p2 = OffsetMetersFromCenter(center, radius * 1.15 * cos(dirRad + 2.0 * M_PI / 3.0), radius * 1.15 * sin(dirRad + 2.0 * M_PI / 3.0));
    return @[
        [NSValue valueWithMKCoordinate:center],
        [NSValue valueWithMKCoordinate:p1],
        [NSValue valueWithMKCoordinate:p2],
        [NSValue valueWithMKCoordinate:center]
    ];
}

+ (void)generateRouteFromPrompt:(NSString *)prompt
                         center:(CLLocationCoordinate2D)center
                   searchRegion:(MKCoordinateRegion)region
                defaultSpeedMPS:(double)defaultSpeedMPS
                     completion:(void (^)(SmartRouteResult * _Nullable result, NSError * _Nullable error))completion {
    NSString *trimmed = [prompt stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) {
        NSError *err = [NSError errorWithDomain:@"SmartRouteGenerator" code:1 userInfo:@{NSLocalizedDescriptionKey: @"请输入路线描述，例如「3公里 沿路环线」"}];
        completion(nil, err);
        return;
    }

    BOOL hasMode = NO;
    RouteTransportMode mode = RouteTransportModeRun;
    if ([trimmed containsString:@"步行"] || [trimmed containsString:@"散步"] || [trimmed containsString:@"健走"] || [trimmed containsString:@"走路"]) {
        hasMode = YES; mode = RouteTransportModeWalk;
    } else if ([trimmed containsString:@"骑行"] || [trimmed containsString:@"单车"] || [trimmed containsString:@"自行车"]) {
        hasMode = YES; mode = RouteTransportModeCycle;
    } else if ([trimmed containsString:@"驾车"] || [trimmed containsString:@"开车"] || [trimmed containsString:@"自驾"]) {
        hasMode = YES; mode = RouteTransportModeDrive;
    } else if ([trimmed containsString:@"跑"] || [trimmed containsString:@"马拉松"] || [trimmed containsString:@"半马"] || [trimmed containsString:@"全马"]) {
        hasMode = YES; mode = RouteTransportModeRun;
    }

    MKDirectionsTransportType mkTransport = (mode == RouteTransportModeDrive)
        ? MKDirectionsTransportTypeAutomobile
        : MKDirectionsTransportTypeWalking;

    // 目的地搜索
    NSString *destQuery = [self extractDestinationFromText:trimmed];
    if (destQuery.length >= 2) {
        MKLocalSearchRequest *sreq = [[MKLocalSearchRequest alloc] init];
        sreq.naturalLanguageQuery = destQuery;
        sreq.region = MKCoordinateRegionMakeWithDistance(center, 30000, 30000);
        MKLocalSearch *search = [[MKLocalSearch alloc] initWithRequest:sreq];
        [search startWithCompletionHandler:^(MKLocalSearchResponse * _Nullable response, NSError * _Nullable error) {
            MKMapItem *item = response.mapItems.firstObject;
            if (!item) {
                NSError *notFound = [NSError errorWithDomain:@"SmartRouteGenerator" code:2 userInfo:@{NSLocalizedDescriptionKey: [NSString stringWithFormat:@"未在附近找到地点「%@」，请换个名称或直接输入距离（如「3公里 沿路环线」）", destQuery]}];
                completion(nil, notFound);
                return;
            }
            CLLocationCoordinate2D destCoord = item.placemark.coordinate;
            BOOL isRoundTrip = ([trimmed containsString:@"往返"] || [trimmed containsString:@"折返"] || [trimmed containsString:@"来回"]);
            NSArray<NSValue *> *wps = isRoundTrip
                ? @[[NSValue valueWithMKCoordinate:center], [NSValue valueWithMKCoordinate:destCoord], [NSValue valueWithMKCoordinate:center]]
                : @[[NSValue valueWithMKCoordinate:center], [NSValue valueWithMKCoordinate:destCoord]];
            [self routeRoadWaypoints:wps transportType:mkTransport completion:^(NSArray<NSValue *> * _Nullable merged) {
                NSArray<NSValue *> *finalPts = merged ?: wps;
                double distKm = PathLengthMeters(finalPts) / 1000.0;
                SmartRouteResult *res = [[SmartRouteResult alloc] init];
                res.coordinates = finalPts;
                res.title = [NSString stringWithFormat:@"%@%@（%.2f km）", isRoundTrip ? @"往返 " : @"前往 ", item.name ?: destQuery, distKm];
                res.subtitle = [NSString stringWithFormat:@"已沿真实道路生成 %lu 个轨迹点", (unsigned long)finalPts.count];
                res.closedLoop = isRoundTrip;
                res.suggestedLaps = 1;
                res.hasSuggestedTransportMode = hasMode;
                res.suggestedTransportMode = mode;
                completion(res, nil);
            }];
        }];
        return;
    }

    // 距离解析
    double targetMeters = -1.0;
    double kmVal = [self parseDoubleAfterRegex:@"(\\d+(?:\\.\\d+)?)\\s*(?:公里|千米|km)" inText:trimmed];
    double mVal = [self parseDoubleAfterRegex:@"(\\d+(?:\\.\\d+)?)\\s*(?:米|m)(?!in)" inText:trimmed];
    if (kmVal > 0.0) {
        targetMeters = kmVal * 1000.0;
    } else if (mVal > 0.0) {
        targetMeters = mVal;
    } else if ([trimmed containsString:@"半马"]) {
        targetMeters = 21100.0;
    } else if ([trimmed containsString:@"全马"]) {
        targetMeters = 42195.0;
    } else {
        double mins = [self parseDoubleAfterRegex:@"(\\d+(?:\\.\\d+)?)\\s*(?:分钟|分|min)" inText:trimmed];
        double hrs = [self parseDoubleAfterRegex:@"(\\d+(?:\\.\\d+)?)\\s*(?:小时|h)" inText:trimmed];
        double speed = fmax(1.2, defaultSpeedMPS);
        if (mins > 0.0) targetMeters = mins * 60.0 * speed;
        else if (hrs > 0.0) targetMeters = hrs * 3600.0 * speed;
    }
    if (targetMeters <= 0.0) {
        targetMeters = (mode == RouteTransportModeCycle) ? 8000.0 : ((mode == RouteTransportModeDrive) ? 12000.0 : 3000.0);
    }
    targetMeters = fmax(300.0, fmin(50000.0, targetMeters));

    SmartRouteShape shape = SmartRouteShapeRoadLoop;
    if ([trimmed containsString:@"操场"] || [trimmed containsString:@"田径"] || [trimmed containsString:@"跑道"]) {
        shape = SmartRouteShapeTrack400m;
    } else if ([trimmed containsString:@"心形"] || [trimmed containsString:@"爱心"]) {
        shape = SmartRouteShapeHeart;
    } else if ([trimmed containsString:@"8字"] || [trimmed containsString:@"八字"]) {
        shape = SmartRouteShapeFigureEight;
    } else if ([trimmed containsString:@"折返"] || [trimmed containsString:@"往返"] || [trimmed containsString:@"直线"]) {
        shape = SmartRouteShapeOutAndBack;
    }

    if (shape == SmartRouteShapeTrack400m) {
        NSInteger laps = MAX(1, (NSInteger)llround(targetMeters / 400.0));
        double bearingDeg = [self parseTrackBearingDegreesFromText:trimmed];
        NSArray<NSValue *> *track = [RouteSimEngine generateStandard400mTrackAroundCenter:center bearingDegrees:bearingDeg];
        SmartRouteResult *res = [[SmartRouteResult alloc] init];
        res.coordinates = track;
        res.title = [NSString stringWithFormat:@"智能操场 · %.1f km（%ld 圈）", targetMeters / 1000.0, (long)laps];
        res.subtitle = (fabs(bearingDeg) > 0.1)
            ? [NSString stringWithFormat:@"400m 标准跑道（偏转 %.0f°）· 自动匹配 %ld 圈", bearingDeg, (long)laps]
            : [NSString stringWithFormat:@"400m 标准跑道（南北向）· 自动匹配 %ld 圈", (long)laps];
        res.closedLoop = YES;
        res.suggestedLaps = laps;
        res.hasSuggestedTransportMode = hasMode;
        res.suggestedTransportMode = mode;
        completion(res, nil);
        return;
    }

    if (shape == SmartRouteShapeHeart || shape == SmartRouteShapeFigureEight) {
        NSArray<NSValue *> *pts = (shape == SmartRouteShapeHeart)
            ? [self generateHeartLoopAround:center targetMeters:targetMeters]
            : [self generateFigureEightAround:center targetMeters:targetMeters];
        NSString *shapeName = (shape == SmartRouteShapeHeart) ? @"爱心环线" : @"8 字形环线";
        SmartRouteResult *res = [[SmartRouteResult alloc] init];
        res.coordinates = pts;
        res.title = [NSString stringWithFormat:@"%@ · %.2f km", shapeName, PathLengthMeters(pts) / 1000.0];
        res.subtitle = [NSString stringWithFormat:@"已生成 %lu 个平滑曲线点", (unsigned long)pts.count];
        res.closedLoop = YES;
        res.suggestedLaps = 1;
        res.hasSuggestedTransportMode = hasMode;
        res.suggestedTransportMode = mode;
        completion(res, nil);
        return;
    }

    BOOL hasDir = NO;
    double dirRad = [self parseDirectionRadiansFromText:trimmed hasDirection:&hasDir];

    if (shape == SmartRouteShapeOutAndBack) {
        double halfDist = targetMeters * 0.42;
        CLLocationCoordinate2D farPt = OffsetMetersFromCenter(center, halfDist * cos(dirRad), halfDist * sin(dirRad));
        NSArray<NSValue *> *wps = @[[NSValue valueWithMKCoordinate:center], [NSValue valueWithMKCoordinate:farPt], [NSValue valueWithMKCoordinate:center]];
        [self routeRoadWaypoints:wps transportType:mkTransport completion:^(NSArray<NSValue *> * _Nullable merged) {
            NSArray<NSValue *> *finalPts = merged;
            if (!finalPts) {
                NSMutableArray<NSValue *> *fallback = [NSMutableArray array];
                NSInteger steps = 40;
                for (NSInteger i = 0; i <= steps; i++) {
                    double t = (double)i / (double)steps;
                    [fallback addObject:[NSValue valueWithMKCoordinate:OffsetMetersFromCenter(center, targetMeters * 0.5 * t * cos(dirRad), targetMeters * 0.5 * t * sin(dirRad))]];
                }
                for (NSInteger i = steps - 1; i >= 0; i--) {
                    double t = (double)i / (double)steps;
                    [fallback addObject:[NSValue valueWithMKCoordinate:OffsetMetersFromCenter(center, targetMeters * 0.5 * t * cos(dirRad), targetMeters * 0.5 * t * sin(dirRad))]];
                }
                finalPts = fallback;
            }
            SmartRouteResult *res = [[SmartRouteResult alloc] init];
            res.coordinates = finalPts;
            res.title = [NSString stringWithFormat:@"智能折返路线 · %.2f km", PathLengthMeters(finalPts) / 1000.0];
            res.subtitle = merged ? [NSString stringWithFormat:@"已贴合真实道路（%lu 点）", (unsigned long)finalPts.count] : @"已生成平滑折返路线";
            res.closedLoop = YES;
            res.suggestedLaps = 1;
            res.hasSuggestedTransportMode = hasMode;
            res.suggestedTransportMode = mode;
            completion(res, nil);
        }];
        return;
    }

    // 沿真实道路环线 + 里程误差闭环校准（若偏差 > 22%，自动缩放半径重算一次）
    double initRadius = targetMeters / (2.0 * M_PI * 1.32);
    NSArray<NSValue *> *wps1 = [self loopWaypointsForCenter:center radius:initRadius dirRad:dirRad];

    void (^finishLoop)(NSArray<NSValue *> *, BOOL) = ^(NSArray<NSValue *> *pts, BOOL calibrated) {
        NSArray<NSValue *> *finalPts = pts;
        NSString *sub = nil;
        if (finalPts) {
            sub = [NSString stringWithFormat:@"已沿真实道路生成环线（%lu 点%@）", (unsigned long)finalPts.count, calibrated ? @" · 已校准里程" : @""];
        } else {
            finalPts = [self generateOrganicLoopAround:center targetMeters:targetMeters];
            sub = [NSString stringWithFormat:@"已生成平滑有机环线（%lu 点）", (unsigned long)finalPts.count];
        }
        SmartRouteResult *res = [[SmartRouteResult alloc] init];
        res.coordinates = finalPts;
        res.title = [NSString stringWithFormat:@"智能环线 · %.2f km", PathLengthMeters(finalPts) / 1000.0];
        res.subtitle = sub;
        res.closedLoop = YES;
        res.suggestedLaps = 1;
        res.hasSuggestedTransportMode = hasMode;
        res.suggestedTransportMode = mode;
        completion(res, nil);
    };

    [self routeRoadWaypoints:wps1 transportType:mkTransport completion:^(NSArray<NSValue *> * _Nullable merged1) {
        if (!merged1) {
            finishLoop(nil, NO);
            return;
        }
        double len1 = PathLengthMeters(merged1);
        double ratio = (len1 > 50.0) ? (targetMeters / len1) : 1.0;
        if (fabs(1.0 - ratio) > 0.22) {
            double clampedRatio = fmax(0.42, fmin(1.85, ratio));
            NSArray<NSValue *> *wps2 = [self loopWaypointsForCenter:center radius:(initRadius * clampedRatio) dirRad:dirRad];
            [self routeRoadWaypoints:wps2 transportType:mkTransport completion:^(NSArray<NSValue *> * _Nullable merged2) {
                if (merged2) {
                    double err1 = fabs(len1 - targetMeters);
                    double err2 = fabs(PathLengthMeters(merged2) - targetMeters);
                    finishLoop((err2 < err1) ? merged2 : merged1, (err2 < err1));
                } else {
                    finishLoop(merged1, NO);
                }
            }];
        } else {
            finishLoop(merged1, NO);
        }
    }];
}

@end
