#import "KXVoice.h"
#import <AVFoundation/AVFoundation.h>
#import "KXOpus.h"
#import "KXFiles.h"
#import "KXTL.h"

NSString *const KXVoicePlayerChangedNotification = @"KXVoicePlayerChanged";

// Recording and playing share one session: play-and-record, out of the speaker (not the earpiece)
static void KXUseVoiceAudioSession(bool recording) {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *error = nil;
    if (recording) {
        [session setCategory:AVAudioSessionCategoryPlayAndRecord withOptions:AVAudioSessionCategoryOptionDefaultToSpeaker error:&error];
    } else {
        [session setCategory:AVAudioSessionCategoryPlayback error:&error];
    }
    [session setActive:YES error:&error];
}

@interface KXVoiceRecorder () <AVAudioRecorderDelegate>
@end

@implementation KXVoiceRecorder {
    AVAudioRecorder *_recorder;
    NSString *_path;
}

- (bool)start {
    KXUseVoiceAudioSession(true);
    if (![AVAudioSession sharedInstance].inputAvailable) {
        return false;
    }
    _path = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"voice-%u.wav", arc4random()]];
    NSDictionary *settings = @{
        AVFormatIDKey: @(kAudioFormatLinearPCM),
        AVSampleRateKey: @16000.0,
        AVNumberOfChannelsKey: @1,
        AVLinearPCMBitDepthKey: @16,
        AVLinearPCMIsFloatKey: @NO,
        AVLinearPCMIsBigEndianKey: @NO
    };
    NSError *error = nil;
    _recorder = [[AVAudioRecorder alloc] initWithURL:[NSURL fileURLWithPath:_path] settings:settings error:&error];
    if (_recorder == nil) {
        NSLog(@"[kx7] recorder: %@", error);
        return false;
    }
    _recorder.meteringEnabled = YES;
    _recorder.delegate = self;
    if (![_recorder prepareToRecord] || ![_recorder record]) {
        _recorder = nil;
        return false;
    }
    return true;
}

- (NSTimeInterval)currentTime {
    return _recorder.currentTime;
}

- (float)level {
    if (_recorder == nil) {
        return 0;
    }
    [_recorder updateMeters];
    float db = [_recorder averagePowerForChannel:0]; // -160..0
    return MAX(0.0f, MIN(1.0f, (db + 50.0f) / 50.0f));
}

- (void)stopWithCompletion:(void (^)(NSData *, int, NSData *))completion {
    NSTimeInterval length = _recorder.currentTime;
    [_recorder stop];
    _recorder = nil;
    NSString *path = _path;
    _path = nil;
    if (length < 0.5) {
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        completion(nil, 0, nil);
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSData *wav = [NSData dataWithContentsOfFile:path];
        [[NSFileManager defaultManager] removeItemAtPath:path error:nil];
        int rate = 0, channels = 0;
        NSData *pcm = KXPCMFromWAV(wav, &rate, &channels);
        NSData *ogg = nil, *waveform = nil;
        int duration = 0;
        if (pcm != nil && channels == 1) {
            NSUInteger count = pcm.length / 2;
            ogg = KXOggOpusFromPCM(pcm.bytes, count, rate);
            waveform = KXWaveformFromPCM(pcm.bytes, count);
            duration = MAX(1, (int)lround((double)count / rate));
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(ogg, duration, waveform);
        });
    });
}

- (void)cancel {
    [_recorder stop];
    [_recorder deleteRecording];
    _recorder = nil;
    _path = nil;
}

@end

@interface KXVoicePlayer () <AVAudioPlayerDelegate>
@end

@implementation KXVoicePlayer {
    AVAudioPlayer *_player;
    int64_t _documentId;
    bool _loading;
}

+ (instancetype)shared {
    static KXVoicePlayer *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shared = [[KXVoicePlayer alloc] init];
    });
    return shared;
}

- (int64_t)documentId {
    return _documentId;
}

- (bool)loading {
    return _loading;
}

- (NSTimeInterval)currentTime {
    return _player.currentTime;
}

- (NSTimeInterval)duration {
    return _player.duration;
}

- (void)changed {
    [[NSNotificationCenter defaultCenter] postNotificationName:KXVoicePlayerChangedNotification object:self];
}

- (void)stop {
    [_player stop];
    _player = nil;
    _documentId = 0;
    _loading = false;
    [self changed];
}

- (void)toggleDocument:(KXTLObject *)document {
    int64_t documentId = [document int64:@"id"];
    if (documentId == _documentId) {
        if (_player.playing) {
            [_player pause];
        } else if (_player != nil) {
            KXUseVoiceAudioSession(false);
            [_player play];
        }
        [self changed];
        return;
    }
    [self stop];
    _documentId = documentId;
    _loading = true;
    [self changed];
    NSString *wavPath = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"voice-%lld.wav", documentId]];
    void (^play)(void) = ^{
        if (self->_documentId != documentId) {
            return;
        }
        self->_loading = false;
        KXUseVoiceAudioSession(false);
        self->_player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:wavPath] error:nil];
        self->_player.delegate = self;
        if (self->_player == nil || ![self->_player play]) {
            self->_player = nil;
            self->_documentId = 0;
        }
        [self changed];
    };
    if ([[NSFileManager defaultManager] fileExistsAtPath:wavPath]) {
        play();
        return;
    }
    [[KXFiles shared] fileForDocument:document completion:^(NSString *path) {
        if (path == nil || self->_documentId != documentId) {
            if (self->_documentId == documentId) {
                [self stop];
            }
            return;
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSData *data = [NSData dataWithContentsOfFile:path];
            // Opus voice notes, or (from other apps) something the system plays itself
            NSData *wav = KXWAVFromOggOpus(data, NULL);
            bool ok = wav != nil ? [wav writeToFile:wavPath atomically:YES] : [[NSFileManager defaultManager] copyItemAtPath:path toPath:wavPath error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ok) {
                    play();
                } else if (self->_documentId == documentId) {
                    [self stop];
                }
            });
        });
    }];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    (void)flag;
    if (player == _player) {
        [self stop];
    }
}

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    (void)error;
    if (player == _player) {
        [self stop];
    }
}

@end

@implementation KXWaveformView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        self.userInteractionEnabled = false;
    }
    return self;
}

- (void)setWaveform:(NSData *)waveform {
    _waveform = waveform;
    [self setNeedsDisplay];
}

- (void)setProgress:(float)progress {
    if (fabsf(progress - _progress) > 0.001f) {
        _progress = progress;
        [self setNeedsDisplay];
    }
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGSize size = self.bounds.size;
    NSUInteger bars = (NSUInteger)MAX(1, floorf((float)(size.width + 1) / 3));
    NSArray *values = KXWaveformValues(_waveform, bars);
    for (NSUInteger i = 0; i < bars; i++) {
        float value = _waveform.length > 0 ? [values[i] intValue] / 31.0f : 0.15f;
        CGFloat height = MAX(2, roundf((float)(value * size.height)));
        bool played = (i + 0.5f) / bars <= _progress;
        [(played ? _playedColor : _color) ?: [UIColor grayColor] setFill];
        UIRectFill(CGRectMake(i * 3, size.height - height, 2, height));
    }
}

@end
