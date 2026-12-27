// Host test of the Lottie player: renders frames of .tgs files to PNG (argv: out dir, files...), and checks that
// every animation parses and draws something.
#import <Foundation/Foundation.h>
#import "KXLottie.h"

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 3) {
            return 2;
        }
        NSString *outDir = [NSString stringWithUTF8String:argv[1]];
        int failures = 0;
        for (int a = 2; a < argc; a++) {
            NSString *path = [NSString stringWithUTF8String:argv[a]];
            KXLottieAnimation *animation = [KXLottieAnimation animationWithTGSData:[NSData dataWithContentsOfFile:path]];
            if (animation == nil) {
                printf("FAIL parse %s\n", argv[a]);
                failures++;
                continue;
            }
            NSDate *start = [NSDate date];
            int frames = 0;
            bool drew = false;
            for (double f = animation.inFrame; f < animation.outFrame; f += (animation.outFrame - animation.inFrame) / 6.0) {
                CGImageRef image = [animation copyImageAtFrame:f side:256];
                cairo_surface_flush(image->surface);
                const uint32_t *pixels = (const uint32_t *)cairo_image_surface_get_data(image->surface);
                for (int i = 0; i < 256 * 256 && !drew; i++) {
                    drew = (pixels[i] >> 24) != 0;
                }
                if (frames == 0 || frames == 3) {
                    NSString *png = [outDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@_%d.png", [[path lastPathComponent] stringByDeletingPathExtension], frames]];
                    KXHostWritePNG(image, [png fileSystemRepresentation]);
                }
                CGImageRelease(image);
                frames++;
            }
            double ms = [[NSDate date] timeIntervalSinceDate:start] * 1000.0 / frames;
            if (!drew && ![[path lastPathComponent] isEqualToString:@"tiny.tgs"]) { // tiny.tgs has no layers
                printf("FAIL empty %s\n", argv[a]);
                failures++;
            }
            printf("%-40s %.1f ms/frame\n", [[path lastPathComponent] UTF8String], ms);
        }
        printf("Lottie tests: %d failures\n", failures);
        return failures > 0 ? 1 : 0;
    }
}
