#import <Foundation/Foundation.h>

// Voice messages are Ogg Opus files. iOS 6 can neither record nor play Opus, so kx7 carries libopus,
// libogg and opusfile (ThirdParty) and converts: recorded 16 kHz PCM -> Ogg Opus, Ogg Opus -> 16-bit WAV.

// Mono 16-bit samples at sampleRate (8000, 12000, 16000, 24000 or 48000) -> an Ogg Opus file (nil on failure)
NSData *KXOggOpusFromPCM(const int16_t *samples, NSUInteger count, int sampleRate);

// An Ogg Opus file -> a 48 kHz mono 16-bit WAV file (what AVAudioPlayer plays). duration in seconds (may be NULL)
NSData *KXWAVFromOggOpus(NSData *ogg, double *duration);

// A WAV file (as AVAudioRecorder writes it: 16-bit linear PCM) -> its samples; sampleRate/channels out
NSData *KXPCMFromWAV(NSData *wav, int *sampleRate, int *channels);

// Telegram's voice waveform: 100 peaks of 5 bits, packed little-endian (documentAttributeAudio.waveform)
NSData *KXWaveformFromPCM(const int16_t *samples, NSUInteger count);
// ...and back: `count` values 0..31
NSArray *KXWaveformValues(NSData *waveform, NSUInteger count);
