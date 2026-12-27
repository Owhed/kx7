// Host test for voice messages: PCM -> Ogg Opus -> WAV round trip, waveform packing, decoding a real file.
#import <Foundation/Foundation.h>
#include <math.h>
#import "KXOpus.h"

int main(int argc, char **argv) {
    @autoreleasepool {
        int failures = 0;
        int rate = 16000;
        NSUInteger count = (NSUInteger)rate * 3;
        int16_t *pcm = malloc(count * sizeof(int16_t));
        for (NSUInteger i = 0; i < count; i++) {
            double t = (double)i / rate;
            pcm[i] = (int16_t)(8000 * sin(2 * M_PI * 440 * t) * (0.5 + 0.5 * sin(2 * M_PI * 0.5 * t)));
        }
        NSData *ogg = KXOggOpusFromPCM(pcm, count, rate);
        if (ogg == nil || memcmp(ogg.bytes, "OggS", 4) != 0) {
            printf("FAIL encode\n");
            failures++;
        }
        double duration = 0;
        NSData *wav = KXWAVFromOggOpus(ogg, &duration);
        int outRate = 0, channels = 0;
        NSData *back = KXPCMFromWAV(wav, &outRate, &channels);
        printf("ogg %lu bytes, wav %lu bytes, %.3f s, %d Hz, %d ch\n", (unsigned long)ogg.length, (unsigned long)wav.length, duration, outRate, channels);
        if (fabs(duration - 3.0) > 0.01 || outRate != 48000 || channels != 1 || back.length != wav.length - 44) {
            printf("FAIL decode\n");
            failures++;
        }
        // energy of the decoded tone near the original (48k: 3x the samples)
        const int16_t *d = back.bytes;
        double e1 = 0, e2 = 0;
        for (NSUInteger i = 0; i < count; i++) e1 += (double)pcm[i] * pcm[i];
        for (NSUInteger i = 0; i < back.length / 2; i++) e2 += (double)d[i] * d[i];
        double ratio = (e2 / 3) / e1;
        printf("energy ratio %.3f\n", ratio);
        if (ratio < 0.7 || ratio > 1.3) {
            printf("FAIL energy\n");
            failures++;
        }
        NSData *waveform = KXWaveformFromPCM(pcm, count);
        NSArray *values = KXWaveformValues(waveform, 100);
        if (waveform.length != 63 || [values[16] intValue] < 28 || [values[50] intValue] > 2) {
            printf("FAIL waveform %s\n", [[values description] UTF8String]);
            failures++;
        }
        for (int i = 1; i < argc; i++) {
            NSData *file = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[i]]];
            double seconds = 0;
            NSData *decoded = KXWAVFromOggOpus(file, &seconds);
            printf("%s: %.2f s\n", argv[i], seconds);
            if (decoded == nil) {
                failures++;
            }
        }
        free(pcm);
        printf("Opus tests: %d failures\n", failures);
        return failures == 0 ? 0 : 1;
    }
}
