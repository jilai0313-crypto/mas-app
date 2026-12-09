#import "BackgroundKeepAliveManager.h"
#import <AVFoundation/AVFoundation.h>

@interface BackgroundKeepAliveManager ()
@property (nonatomic, strong) NSMutableSet<NSString *> *activeReasons;
@property (nonatomic, strong, nullable) AVAudioPlayer *silentPlayer;
@property (nonatomic, strong) NSData *cachedWavData;
@property (nonatomic, assign) BOOL interruptedWhileActive;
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
        _cachedWavData = [self buildSilentWavData];
        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        [nc addObserver:self
               selector:@selector(handleAudioInterruption:)
                   name:AVAudioSessionInterruptionNotification
                 object:[AVAudioSession sharedInstance]];
        [nc addObserver:self
               selector:@selector(handleMediaServicesReset:)
                   name:AVAudioSessionMediaServicesWereResetNotification
                 object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (BOOL)isPlaying {
    return (self.silentPlayer != nil && self.silentPlayer.isPlaying);
}

- (NSData *)buildSilentWavData {
    uint32_t sampleRate = 8000;
    uint16_t numChannels = 1;
    uint16_t bitsPerSample = 16;
    uint32_t dataSize = sampleRate * numChannels * (bitsPerSample / 8);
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
    [wav increaseLengthBy:dataSize];
    return [wav copy];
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
            self.silentPlayer.volume = 0.0f;
            [self.silentPlayer prepareToPlay];
        } else {
            self.silentPlayer = nil;
        }
    }
    [self.silentPlayer play];
}

- (void)stopPlayerNow {
    if (self.silentPlayer) {
        [self.silentPlayer stop];
        self.silentPlayer = nil;
    }
}

- (void)retainKeepAliveForReason:(NSString *)reason {
    if (reason.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.activeReasons addObject:reason];
        [self startPlayerIfNeeded];
    });
}

- (void)releaseKeepAliveForReason:(NSString *)reason {
    if (reason.length == 0) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.activeReasons removeObject:reason];
        if (self.activeReasons.count == 0) {
            self.interruptedWhileActive = NO;
            [self stopPlayerNow];
        }
    });
}

- (void)stopAll {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.activeReasons removeAllObjects];
        self.interruptedWhileActive = NO;
        [self stopPlayerNow];
    });
}

#pragma mark - 音频中断与服务重置自动恢复

- (void)handleAudioInterruption:(NSNotification *)notification {
    NSNumber *typeVal = notification.userInfo[AVAudioSessionInterruptionTypeKey];
    if (!typeVal) return;
    AVAudioSessionInterruptionType type = (AVAudioSessionInterruptionType)[typeVal unsignedIntegerValue];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (type == AVAudioSessionInterruptionTypeBegan) {
            if (self.activeReasons.count > 0) {
                self.interruptedWhileActive = YES;
            }
        } else if (type == AVAudioSessionInterruptionTypeEnded) {
            if (self.activeReasons.count > 0 && self.interruptedWhileActive) {
                self.interruptedWhileActive = NO;
                [self stopPlayerNow];
                [self startPlayerIfNeeded];
            }
        }
    });
}

- (void)handleMediaServicesReset:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self stopPlayerNow];
        if (self.activeReasons.count > 0) {
            [self startPlayerIfNeeded];
        }
    });
}

@end
