#import "BackgroundKeepAliveManager.h"
#import <AVFoundation/AVFoundation.h>
#import <UIKit/UIKit.h>

@interface BackgroundKeepAliveManager ()
@property (nonatomic, strong) NSMutableSet<NSString *> *activeReasons;
@property (nonatomic, strong, nullable) AVAudioPlayer *silentPlayer;
@property (nonatomic, strong) NSData *cachedWavData;
@property (nonatomic, assign) BOOL interruptedWhileActive;
@property (nonatomic, assign) UIBackgroundTaskIdentifier bgTaskId;
@end

@implementation BackgroundKeepAliveManager

+ (instancetype)sharedManager {
    static BackgroundKeepAliveManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[BackgroundKeepAliveManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _activeReasons = [NSMutableSet set];
        _cachedWavData = [self buildSubAudibleDitherWavData];
        _bgTaskId = UIBackgroundTaskInvalid;

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self
               selector:@selector(handleAudioInterruption:)
                   name:AVAudioSessionInterruptionNotification
                 object:[AVAudioSession sharedInstance]];
        [nc addObserver:self
               selector:@selector(handleMediaServicesReset:)
                   name:AVAudioSessionMediaServicesWereResetNotification
                 object:nil];
        [nc addObserver:self
               selector:@selector(handleSilenceSecondaryAudioHint:)
                   name:AVAudioSessionSilenceSecondaryAudioHintNotification
                 object:[AVAudioSession sharedInstance]];
        [nc addObserver:self
               selector:@selector(handleAppDidEnterBackground:)
                   name:UIApplicationDidEnterBackgroundNotification
                 object:nil];
        [nc addObserver:self
               selector:@selector(handleAppWillEnterForeground:)
                   name:UIApplicationWillEnterForegroundNotification
                 object:nil];
    }
    return self;
}

- (void)dealloc {
    [self endBackgroundTaskIfNeeded];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isPlaying {
    return (self.silentPlayer != nil && self.silentPlayer.isPlaying);
}

/// 生成 ±1 LSB (-90.3 dBFS) 极微幅交变 PCM 波形，人耳绝对不可闻，但可防止 iOS 17 audiomxd 识别纯 0x00 数字零流而挂起后台定时器
- (NSData *)buildSubAudibleDitherWavData {
    uint32_t sampleRate = 8000;
    uint16_t numChannels = 1;
    uint16_t bitsPerSample = 16;
    uint32_t numSamples = sampleRate * 2; // 2 秒循环缓冲，降低解码切换开销
    uint32_t dataSize = numSamples * numChannels * (bitsPerSample / 8);
    uint32_t chunkSize = 36 + dataSize;
    uint32_t byteRate = sampleRate * numChannels * (bitsPerSample / 8);
    uint16_t blockAlign = numChannels * (bitsPerSample / 8);

    NSMutableData *wav = [NSMutableData dataWithCapacity:(44 + dataSize)];
    [wav appendBytes:"RIFF" length:4];
    [wav appendBytes:&chunkSize length:4];
    [wav appendBytes:"WAVEfmt " length:8];
    uint32_t subchunk1Size = 16;
    uint16_t audioFormat = 1;
    [wav appendBytes:&subchunk1Size length:4];
    [wav appendBytes:&audioFormat length:2];
    [wav appendBytes:&numChannels length:2];
    [wav appendBytes:&sampleRate length:4];
    [wav appendBytes:&byteRate length:4];
    [wav appendBytes:&blockAlign length:2];
    [wav appendBytes:&bitsPerSample length:2];
    [wav appendBytes:"data" length:4];
    [wav appendBytes:&dataSize length:4];

    NSUInteger headerLen = wav.length;
    [wav increaseLengthBy:dataSize];
    int16_t *pcm = (int16_t *)((uint8_t *)wav.mutableBytes + headerLen);
    for (uint32_t i = 0; i < numSamples; i++) {
        pcm[i] = (i & 1) ? 1 : -1;
    }
    return [wav copy];
}

- (void)beginBackgroundTaskIfNeeded {
    if (self.activeReasons.count == 0) return;
    UIApplication *app = [UIApplication sharedApplication];
    if (!app) return;

    UIBackgroundTaskIdentifier oldTask = self.bgTaskId;
    __weak typeof(self) weakSelf = self;
    self.bgTaskId = [app beginBackgroundTaskWithName:@"com.research.syslocsim.keepalive" expirationHandler:^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf startPlayerIfNeeded];
        if (strongSelf.bgTaskId != UIBackgroundTaskInvalid) {
            UIBackgroundTaskIdentifier expiring = strongSelf.bgTaskId;
            strongSelf.bgTaskId = UIBackgroundTaskInvalid;
            [app endBackgroundTask:expiring];
        }
    }];
    if (oldTask != UIBackgroundTaskInvalid) {
        [app endBackgroundTask:oldTask];
    }
}

- (void)endBackgroundTaskIfNeeded {
    if (self.bgTaskId != UIBackgroundTaskInvalid) {
        UIBackgroundTaskIdentifier task = self.bgTaskId;
        self.bgTaskId = UIBackgroundTaskInvalid;
        [[UIApplication sharedApplication] endBackgroundTask:task];
    }
}

- (void)startPlayerIfNeeded {
    if (self.activeReasons.count == 0) return;
    if (self.silentPlayer && self.silentPlayer.isPlaying) return;

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback
             withOptions:AVAudioSessionCategoryOptionMixWithOthers
                   error:nil];
    [session setActive:YES error:nil];

    NSError *err = nil;
    if (!self.silentPlayer) {
        self.silentPlayer = [[AVAudioPlayer alloc] initWithData:self.cachedWavData error:&err];
        if (self.silentPlayer && !err) {
            self.silentPlayer.numberOfLoops = -1;
            self.silentPlayer.volume = 0.01f;
            [self.silentPlayer prepareToPlay];
        } else {
            self.silentPlayer = nil;
        }
    }
    if (self.silentPlayer && ![self.silentPlayer play]) {
        // 若被微信/导航语音抢占导致句柄失效，立即重建播放器实例
        self.silentPlayer = nil;
        self.silentPlayer = [[AVAudioPlayer alloc] initWithData:self.cachedWavData error:&err];
        if (self.silentPlayer && !err) {
            self.silentPlayer.numberOfLoops = -1;
            self.silentPlayer.volume = 0.01f;
            [self.silentPlayer prepareToPlay];
            [self.silentPlayer play];
        }
    }
}

- (void)stopPlayerNow {
    if (self.silentPlayer) {
        [self.silentPlayer stop];
        self.silentPlayer = nil;
    }
    [self endBackgroundTaskIfNeeded];
}

- (void)performOnMainSyncOrAsync:(dispatch_block_t)block {
    if ([NSThread isMainThread]) {
        block();
    } else {
        dispatch_async(dispatch_get_main_queue(), block);
    }
}

- (void)retainKeepAliveForReason:(NSString *)reason {
    if (reason.length == 0) return;
    [self performOnMainSyncOrAsync:^{
        [self.activeReasons addObject:reason];
        [self startPlayerIfNeeded];
    }];
}

- (void)releaseKeepAliveForReason:(NSString *)reason {
    if (reason.length == 0) return;
    [self performOnMainSyncOrAsync:^{
        [self.activeReasons removeObject:reason];
        if (self.activeReasons.count == 0) {
            self.interruptedWhileActive = NO;
            [self stopPlayerNow];
        }
    }];
}

- (void)ensureKeepAliveActive {
    [self performOnMainSyncOrAsync:^{
        if (self.activeReasons.count > 0 && (!self.silentPlayer || !self.silentPlayer.isPlaying)) {
            [self startPlayerIfNeeded];
        }
    }];
}

- (void)stopAll {
    [self performOnMainSyncOrAsync:^{
        [self.activeReasons removeAllObjects];
        self.interruptedWhileActive = NO;
        [self stopPlayerNow];
    }];
}

#pragma mark - 后台切换、音频抢占与服务重置自动自愈

- (void)handleAppDidEnterBackground:(NSNotification *)notification {
    [self performOnMainSyncOrAsync:^{
        if (self.activeReasons.count > 0) {
            [self startPlayerIfNeeded];
            [self beginBackgroundTaskIfNeeded];
        }
    }];
}

- (void)handleAppWillEnterForeground:(NSNotification *)notification {
    [self performOnMainSyncOrAsync:^{
        [self endBackgroundTaskIfNeeded];
        if (self.activeReasons.count > 0) {
            [self startPlayerIfNeeded];
        }
    }];
}

- (void)handleSilenceSecondaryAudioHint:(NSNotification *)notification {
    [self performOnMainSyncOrAsync:^{
        if (self.activeReasons.count > 0) {
            [self startPlayerIfNeeded];
        }
    }];
}

- (void)handleAudioInterruption:(NSNotification *)notification {
    NSNumber *typeVal = notification.userInfo[AVAudioSessionInterruptionTypeKey];
    if (!typeVal) return;
    AVAudioSessionInterruptionType type = (AVAudioSessionInterruptionType)[typeVal unsignedIntegerValue];
    [self performOnMainSyncOrAsync:^{
        if (type == AVAudioSessionInterruptionTypeBegan) {
            if (self.activeReasons.count > 0) {
                self.interruptedWhileActive = YES;
            }
        } else if (type == AVAudioSessionInterruptionTypeEnded) {
            if (self.activeReasons.count > 0) {
                self.interruptedWhileActive = NO;
                [self stopPlayerNow];
                [self startPlayerIfNeeded];
            }
        }
    }];
}

- (void)handleMediaServicesReset:(NSNotification *)notification {
    [self performOnMainSyncOrAsync:^{
        [self stopPlayerNow];
        if (self.activeReasons.count > 0) {
            [self startPlayerIfNeeded];
        }
    }];
}

@end
