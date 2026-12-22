#import <UIKit/UIKit.h>

@class KXTLObject;

extern NSString *const KXVoicePlayerChangedNotification;

// Records a voice message from the microphone: 16 kHz mono PCM, encoded to Ogg Opus when it stops.
@interface KXVoiceRecorder : NSObject

- (bool)start;                       // false: no microphone or the audio session refused
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) float level;      // 0..1, for the recording indicator
// ogg nil when it was too short (under 0.5 s) or failed. Completion on the main thread.
- (void)stopWithCompletion:(void (^)(NSData *ogg, int duration, NSData *waveform))completion;
- (void)cancel;

@end

// Plays voice messages (Ogg Opus, decoded to WAV once) one at a time, from the speaker.
@interface KXVoicePlayer : NSObject

+ (instancetype)shared;
- (void)toggleDocument:(KXTLObject *)document;
- (void)stop;
@property (nonatomic, readonly) int64_t documentId;     // 0 when nothing plays
@property (nonatomic, readonly) bool loading;
@property (nonatomic, readonly) NSTimeInterval currentTime;
@property (nonatomic, readonly) NSTimeInterval duration;

@end

// The bars of a voice message, the played part in the accent colour
@interface KXWaveformView : UIView

@property (nonatomic, strong) NSData *waveform;
@property (nonatomic) float progress;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, strong) UIColor *playedColor;

@end
