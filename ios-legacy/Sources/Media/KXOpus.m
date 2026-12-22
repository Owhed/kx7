#import "KXOpus.h"
#include <opus.h>
#include <ogg/ogg.h>
#include <opusfile/opusfile.h>

static void KXPutLE32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8); p[2] = (uint8_t)(v >> 16); p[3] = (uint8_t)(v >> 24);
}

static void KXPutLE16(uint8_t *p, uint16_t v) {
    p[0] = (uint8_t)v; p[1] = (uint8_t)(v >> 8);
}

static void KXAppendPages(ogg_stream_state *stream, NSMutableData *out, bool flush) {
    ogg_page page;
    while (flush ? ogg_stream_flush(stream, &page) : ogg_stream_pageout(stream, &page)) {
        [out appendBytes:page.header length:(NSUInteger)page.header_len];
        [out appendBytes:page.body length:(NSUInteger)page.body_len];
    }
}

NSData *KXOggOpusFromPCM(const int16_t *samples, NSUInteger count, int sampleRate) {
    if (samples == NULL || count == 0) {
        return nil;
    }
    int error = 0;
    OpusEncoder *encoder = opus_encoder_create(sampleRate, 1, OPUS_APPLICATION_VOIP, &error);
    if (encoder == NULL || error != OPUS_OK) {
        return nil;
    }
    opus_encoder_ctl(encoder, OPUS_SET_BITRATE(32000));
    opus_encoder_ctl(encoder, OPUS_SET_COMPLEXITY(5)); // a Cortex-A8 keeps up comfortably
    opus_encoder_ctl(encoder, OPUS_SET_SIGNAL(OPUS_SIGNAL_VOICE));
    opus_int32 lookahead = 0;
    opus_encoder_ctl(encoder, OPUS_GET_LOOKAHEAD(&lookahead));
    int scale = 48000 / sampleRate;           // granule positions count 48 kHz samples
    int frame = sampleRate / 50;              // 20 ms
    ogg_stream_state stream;
    ogg_stream_init(&stream, (int)arc4random());
    NSMutableData *out = [NSMutableData data];

    // OpusHead
    uint8_t head[19];
    memcpy(head, "OpusHead", 8);
    head[8] = 1;
    head[9] = 1;
    KXPutLE16(head + 10, (uint16_t)(lookahead * scale));
    KXPutLE32(head + 12, (uint32_t)sampleRate);
    KXPutLE16(head + 16, 0);
    head[18] = 0;
    ogg_packet packet;
    memset(&packet, 0, sizeof(packet));
    packet.packet = head;
    packet.bytes = sizeof(head);
    packet.b_o_s = 1;
    ogg_stream_packetin(&stream, &packet);
    KXAppendPages(&stream, out, true);
    // OpusTags
    const char *vendor = "kx7";
    uint8_t tags[8 + 4 + 3 + 4];
    memcpy(tags, "OpusTags", 8);
    KXPutLE32(tags + 8, 3);
    memcpy(tags + 12, vendor, 3);
    KXPutLE32(tags + 15, 0);
    memset(&packet, 0, sizeof(packet));
    packet.packet = tags;
    packet.bytes = sizeof(tags);
    packet.packetno = 1;
    ogg_stream_packetin(&stream, &packet);
    KXAppendPages(&stream, out, true);

    int16_t *buffer = calloc((size_t)frame, sizeof(int16_t));
    uint8_t encoded[1500];
    ogg_int64_t packetNo = 2;
    ogg_int64_t granule = 0;
    // frames until all samples plus the encoder's lookahead are out
    NSUInteger total = count + (NSUInteger)lookahead;
    bool ok = true;
    for (NSUInteger offset = 0; offset < total; offset += (NSUInteger)frame) {
        NSUInteger available = offset < count ? MIN((NSUInteger)frame, count - offset) : 0;
        memset(buffer, 0, (size_t)frame * sizeof(int16_t));
        if (available > 0) {
            memcpy(buffer, samples + offset, available * sizeof(int16_t));
        }
        opus_int32 bytes = opus_encode(encoder, buffer, frame, encoded, sizeof(encoded));
        if (bytes < 0) {
            ok = false;
            break;
        }
        bool last = offset + (NSUInteger)frame >= total;
        granule = last ? (ogg_int64_t)(count + (NSUInteger)lookahead) * scale : granule + frame * scale;
        memset(&packet, 0, sizeof(packet));
        packet.packet = encoded;
        packet.bytes = bytes;
        packet.granulepos = granule;
        packet.packetno = packetNo++;
        packet.e_o_s = last ? 1 : 0;
        ogg_stream_packetin(&stream, &packet);
        KXAppendPages(&stream, out, last);
    }
    free(buffer);
    ogg_stream_clear(&stream);
    opus_encoder_destroy(encoder);
    return ok ? out : nil;
}

NSData *KXWAVFromOggOpus(NSData *ogg, double *duration) {
    if (ogg.length == 0) {
        return nil;
    }
    int error = 0;
    OggOpusFile *file = op_open_memory(ogg.bytes, ogg.length, &error);
    if (file == NULL) {
        return nil;
    }
    NSMutableData *wav = [NSMutableData dataWithLength:44];
    opus_int16 pcm[5760 * 2];
    for (;;) {
        int read = op_read_stereo(file, pcm, (int)(sizeof(pcm) / sizeof(pcm[0])));
        if (read == OP_HOLE) {
            continue;
        }
        if (read <= 0) {
            break;
        }
        // mono: the average of the two channels opusfile gives
        opus_int16 mono[5760];
        for (int i = 0; i < read; i++) {
            mono[i] = (opus_int16)(((int)pcm[2 * i] + (int)pcm[2 * i + 1]) / 2);
        }
        [wav appendBytes:mono length:(NSUInteger)read * sizeof(opus_int16)];
    }
    op_free(file);
    uint32_t dataBytes = (uint32_t)(wav.length - 44);
    if (dataBytes == 0) {
        return nil;
    }
    uint8_t *h = wav.mutableBytes;
    memcpy(h, "RIFF", 4);
    KXPutLE32(h + 4, 36 + dataBytes);
    memcpy(h + 8, "WAVEfmt ", 8);
    KXPutLE32(h + 16, 16);
    KXPutLE16(h + 20, 1);
    KXPutLE16(h + 22, 1);
    KXPutLE32(h + 24, 48000);
    KXPutLE32(h + 28, 48000 * 2);
    KXPutLE16(h + 32, 2);
    KXPutLE16(h + 34, 16);
    memcpy(h + 36, "data", 4);
    KXPutLE32(h + 40, dataBytes);
    if (duration != NULL) {
        *duration = dataBytes / 2 / 48000.0;
    }
    return wav;
}

static uint32_t KXLE32(const uint8_t *p) {
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

NSData *KXPCMFromWAV(NSData *wav, int *sampleRate, int *channels) {
    const uint8_t *b = wav.bytes;
    NSUInteger length = wav.length;
    if (length < 12 || memcmp(b, "RIFF", 4) != 0 || memcmp(b + 8, "WAVE", 4) != 0) {
        return nil;
    }
    int rate = 0, chans = 0, bits = 0;
    NSUInteger offset = 12;
    while (offset + 8 <= length) {
        uint32_t size = KXLE32(b + offset + 4);
        const uint8_t *body = b + offset + 8;
        NSUInteger bodyLength = MIN((NSUInteger)size, length - offset - 8);
        if (memcmp(b + offset, "fmt ", 4) == 0 && bodyLength >= 16) {
            chans = body[2] | (body[3] << 8);
            rate = (int)KXLE32(body + 4);
            bits = body[14] | (body[15] << 8);
        } else if (memcmp(b + offset, "data", 4) == 0) {
            if (bits != 16 || chans < 1 || rate <= 0) {
                return nil;
            }
            if (sampleRate != NULL) {
                *sampleRate = rate;
            }
            if (channels != NULL) {
                *channels = chans;
            }
            return [NSData dataWithBytes:body length:bodyLength & ~(NSUInteger)1];
        }
        offset += 8 + size + (size & 1);
    }
    return nil;
}

NSData *KXWaveformFromPCM(const int16_t *samples, NSUInteger count) {
    const int bars = 100;
    int peaks[100] = {0};
    int maxPeak = 1;
    for (int bar = 0; bar < bars; bar++) {
        NSUInteger from = count * (NSUInteger)bar / bars, to = count * (NSUInteger)(bar + 1) / bars;
        int peak = 0;
        for (NSUInteger i = from; i < to; i++) {
            int v = abs((int)samples[i]);
            if (v > peak) {
                peak = v;
            }
        }
        peaks[bar] = peak;
        maxPeak = MAX(maxPeak, peak);
    }
    uint8_t packed[63] = {0}; // 100 * 5 bits = 500 bits
    for (int bar = 0; bar < bars; bar++) {
        int value = MIN(31, peaks[bar] * 31 / maxPeak);
        int bit = bar * 5;
        uint32_t chunk = (uint32_t)value << (bit % 8);
        packed[bit / 8] |= (uint8_t)chunk;
        packed[bit / 8 + 1] |= (uint8_t)(chunk >> 8);
    }
    return [NSData dataWithBytes:packed length:sizeof(packed)];
}

NSArray *KXWaveformValues(NSData *waveform, NSUInteger count) {
    NSUInteger available = waveform.length * 8 / 5;
    const uint8_t *b = waveform.bytes;
    NSMutableArray *values = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger i = 0; i < count; i++) {
        int value = 0;
        if (available > 0) {
            NSUInteger index = i * available / count;
            NSUInteger bit = index * 5;
            uint32_t chunk = b[bit / 8];
            if (bit / 8 + 1 < waveform.length) {
                chunk |= (uint32_t)b[bit / 8 + 1] << 8;
            }
            value = (int)((chunk >> (bit % 8)) & 31);
        }
        [values addObject:@(value)];
    }
    return values;
}
