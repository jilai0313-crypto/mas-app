#import <Foundation/Foundation.h>
#import <CoreLocation/CoreLocation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LocationSimEngine : NSObject

@property (nonatomic, assign, readonly) BOOL isSimulating;
@property (nonatomic, assign, readonly) CLLocationCoordinate2D activeWGS84Coordinate;

+ (instancetype)sharedEngine;

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                     error:(NSError * _Nullable * _Nullable)error;

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error;

- (BOOL)startSimulationWithWGS84Coordinate:(CLLocationCoordinate2D)wgs84Coord
                                  altitude:(CLLocationDistance)altitude
                        horizontalAccuracy:(CLLocationAccuracy)accuracy
                                    course:(CLLocationDirection)course
                                     speed:(CLLocationSpeed)speed
                                     error:(NSError * _Nullable * _Nullable)error;

- (BOOL)stopSimulationWithError:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
