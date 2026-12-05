#import "GPXRouteParser.h"
#import "CoordTransform.h"
#import <math.h>

@interface GPXRouteParser () <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<NSValue *> *trkCoords;
@property (nonatomic, strong) NSMutableArray<NSValue *> *fallbackCoords;
@property (nonatomic, assign) BOOL sourceIsWGS84;
@end

@implementation GPXRouteParser

+ (NSArray<NSValue *> *)parseCoordinatesFromFileURL:(NSURL *)fileURL
                                    sourceIsWGS84:(BOOL)sourceIsWGS84
                                            error:(NSError * _Nullable * _Nullable)error {
    BOOL accessing = [fileURL startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:fileURL options:0 error:error];
    if (accessing) {
        [fileURL stopAccessingSecurityScopedResource];
    }
    if (!data || data.length == 0) {
        if (error && !*error) {
            *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                         code:2001
                                     userInfo:@{NSLocalizedDescriptionKey: @"无法读取轨迹文件或文件为空。"}];
        }
        return @[];
    }

    NSString *ext = fileURL.pathExtension.lowercaseString;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];

    if ([ext isEqualToString:@"gpx"] || [ext isEqualToString:@"xml"] || (text && [text containsString:@"<gpx"])) {
        GPXRouteParser *parserObj = [[GPXRouteParser alloc] init];
        parserObj.trkCoords = [NSMutableArray array];
        parserObj.fallbackCoords = [NSMutableArray array];
        parserObj.sourceIsWGS84 = sourceIsWGS84;

        NSXMLParser *xmlParser = [[NSXMLParser alloc] initWithData:data];
        xmlParser.delegate = parserObj;
        [xmlParser parse];

        if (parserObj.trkCoords.count >= 2) {
            return [parserObj.trkCoords copy];
        }
        if (parserObj.fallbackCoords.count >= 2) {
            return [parserObj.fallbackCoords copy];
        }
    }

    if (text.length > 0) {
        NSMutableArray<NSValue *> *coords = [NSMutableArray array];
        NSArray<NSString *> *lines = [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
        for (NSString *rawLine in lines) {
            NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (line.length == 0 || [line hasPrefix:@"#"]) continue;
            NSArray<NSString *> *parts = [line componentsSeparatedByString:@","];
            if (parts.count < 2) {
                parts = [line componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            }
            if (parts.count >= 2) {
                double lat = [parts[0] doubleValue];
                double lon = [parts[1] doubleValue];
                CLLocationCoordinate2D c = CLLocationCoordinate2DMake(lat, lon);
                if (CLLocationCoordinate2DIsValid(c) && !(lat == 0.0 && lon == 0.0)) {
                    CLLocationCoordinate2D mapCoord = sourceIsWGS84 ? [CoordTransform wgs84ToGcj02:c] : c;
                    [coords addObject:[NSValue valueWithMKCoordinate:mapCoord]];
                }
            }
        }
        if (coords.count >= 2) {
            return [coords copy];
        }
    }

    if (error) {
        *error = [NSError errorWithDomain:@"com.research.syslocsim"
                                     code:2002
                                 userInfo:@{NSLocalizedDescriptionKey: @"未在文件中解析到至少 2 个有效坐标点，请确认格式为标准 GPX 或每行“纬度,经度”的 CSV/TXT。"}];
    }
    return @[];
}

#pragma mark - Douglas-Peucker 拐点保护抽稀（非递归栈安全实现）

static double PerpendicularDistanceMeters(CLLocationCoordinate2D p, CLLocationCoordinate2D a, CLLocationCoordinate2D b, double cosLat) {
    double px = p.longitude * cosLat * 111320.0;
    double py = p.latitude * 111320.0;
    double ax = a.longitude * cosLat * 111320.0;
    double ay = a.latitude * 111320.0;
    double bx = b.longitude * cosLat * 111320.0;
    double by = b.latitude * 111320.0;

    double dx = bx - ax;
    double dy = by - ay;
    double lenSq = dx * dx + dy * dy;
    if (lenSq < 1e-6) {
        return hypot(px - ax, py - ay);
    }
    double t = ((px - ax) * dx + (py - ay) * dy) / lenSq;
    t = fmax(0.0, fmin(1.0, t));
    double projX = ax + t * dx;
    double projY = ay + t * dy;
    return hypot(px - projX, py - projY);
}

+ (NSArray<NSValue *> *)douglasPeuckerCoords:(const CLLocationCoordinate2D *)pts
                                       count:(NSUInteger)count
                                     epsilon:(double)epsilonMeters
                                      cosLat:(double)cosLat {
    uint8_t *keep = calloc(count, sizeof(uint8_t));
    keep[0] = 1;
    keep[count - 1] = 1;

    NSUInteger *stackStart = malloc(sizeof(NSUInteger) * count);
    NSUInteger *stackEnd = malloc(sizeof(NSUInteger) * count);
    NSInteger top = 0;
    stackStart[top] = 0;
    stackEnd[top] = count - 1;
    top++;

    while (top > 0) {
        top--;
        NSUInteger s = stackStart[top];
        NSUInteger e = stackEnd[top];
        if (e <= s + 1) continue;

        double maxDist = -1.0;
        NSUInteger maxIdx = s;
        for (NSUInteger i = s + 1; i < e; i++) {
            double d = PerpendicularDistanceMeters(pts[i], pts[s], pts[e], cosLat);
            if (d > maxDist) {
                maxDist = d;
                maxIdx = i;
            }
        }
        if (maxDist > epsilonMeters) {
            keep[maxIdx] = 1;
            stackStart[top] = s;
            stackEnd[top] = maxIdx;
            top++;
            stackStart[top] = maxIdx;
            stackEnd[top] = e;
            top++;
        }
    }

    NSMutableArray<NSValue *> *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < count; i++) {
        if (keep[i]) {
            [out addObject:[NSValue valueWithMKCoordinate:pts[i]]];
        }
    }
    free(keep);
    free(stackStart);
    free(stackEnd);
    return [out copy];
}

+ (NSArray<NSValue *> *)simplifyCoordinates:(NSArray<NSValue *> *)coords
                                  maxPoints:(NSUInteger)maxPoints {
    if (coords.count <= maxPoints || maxPoints < 2) {
        return [coords copy];
    }
    NSUInteger count = coords.count;
    CLLocationCoordinate2D *pts = malloc(sizeof(CLLocationCoordinate2D) * count);
    for (NSUInteger i = 0; i < count; i++) {
        pts[i] = [coords[i] MKCoordinateValue];
    }
    double cosLat = fmax(0.2, cos(pts[0].latitude * M_PI / 180.0));

    // 自适应阈值逐步收紧，尽量保留最多拐点细节且不超过 maxPoints
    double eps = 1.2;
    NSArray<NSValue *> *best = nil;
    for (int iter = 0; iter < 10; iter++) {
        best = [self douglasPeuckerCoords:pts count:count epsilon:eps cosLat:cosLat];
        if (best.count <= maxPoints) {
            break;
        }
        eps *= 1.65;
    }
    free(pts);

    if (best.count > maxPoints) {
        NSMutableArray<NSValue *> *fallback = [NSMutableArray arrayWithCapacity:maxPoints];
        double stride = (double)(best.count - 1) / (double)(maxPoints - 1);
        for (NSUInteger i = 0; i < maxPoints; i++) {
            NSUInteger idx = (NSUInteger)llround(i * stride);
            if (idx >= best.count) idx = best.count - 1;
            [fallback addObject:best[idx]];
        }
        return [fallback copy];
    }
    return best ?: [coords copy];
}

#pragma mark - NSXMLParserDelegate

- (void)parser:(NSXMLParser *)parser
didStartElement:(NSString *)elementName
  namespaceURI:(NSString *)namespaceURI
 qualifiedName:(NSString *)qName
    attributes:(NSDictionary<NSString *, NSString *> *)attributeDict {
    NSString *lower = elementName.lowercaseString;
    if ([lower isEqualToString:@"trkpt"] || [lower isEqualToString:@"rtept"] || [lower isEqualToString:@"wpt"]) {
        NSString *latStr = attributeDict[@"lat"];
        NSString *lonStr = attributeDict[@"lon"];
        if (latStr && lonStr) {
            double lat = [latStr doubleValue];
            double lon = [lonStr doubleValue];
            CLLocationCoordinate2D c = CLLocationCoordinate2DMake(lat, lon);
            if (CLLocationCoordinate2DIsValid(c)) {
                CLLocationCoordinate2D mapCoord = self.sourceIsWGS84 ? [CoordTransform wgs84ToGcj02:c] : c;
                NSValue *val = [NSValue valueWithMKCoordinate:mapCoord];
                if ([lower isEqualToString:@"trkpt"]) {
                    [self.trkCoords addObject:val];
                } else {
                    [self.fallbackCoords addObject:val];
                }
            }
        }
    }
}

@end
