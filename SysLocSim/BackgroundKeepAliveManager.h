#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 全局统一后台静音保活管理器（支持引用计数、来电/语音中断自动恢复）
@interface BackgroundKeepAliveManager : NSObject

@property (nonatomic, assign, readonly) BOOL isPlaying;

+ (instancetype)sharedManager;

- (void)retainKeepAliveForReason:(NSString *)reason;
- (void)releaseKeepAliveForReason:(NSString *)reason;
- (void)ensureKeepAliveActive;
- (void)stopAll;

@end

NS_ASSUME_NONNULL_END
