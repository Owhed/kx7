#ifdef KX_LOTTIE_HOST
// host tests (Tests/LottieTests.m): Core Graphics on cairo, no views
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#else
#import <UIKit/UIKit.h>
#endif

// A small Lottie player for Telegram's animated stickers (.tgs: gzipped Lottie JSON), drawn with Core Graphics.
// It covers what the .tgs format allows (shape, null, solid and precomp layers, parenting, groups, paths,
// rectangles, ellipses, stars, fills, strokes, dashes, linear/radial gradients, trim paths, keyframes with
// bezier easing and spatial tangents); images, text, expressions, mattes are not part of .tgs.
@interface KXLottieAnimation : NSObject

+ (instancetype)animationWithTGSData:(NSData *)data;     // gzipped or plain JSON
+ (instancetype)animationWithJSONData:(NSData *)data;

@property (nonatomic, readonly) CGSize size;
@property (nonatomic, readonly) double frameRate;
@property (nonatomic, readonly) double inFrame;
@property (nonatomic, readonly) double outFrame;

// Thread-safe: renders one frame into a new image of the given side (pixels)
- (CGImageRef)copyImageAtFrame:(double)frame side:(int)side CF_RETURNS_RETAINED;

@end

#ifndef KX_LOTTIE_HOST
// Plays a KXLottieAnimation in a view at a reduced frame rate, rendering frames off the main thread.
@interface KXLottieView : UIView

@property (nonatomic, strong) KXLottieAnimation *animation;
@property (nonatomic) double maxFrameRate;  // 15 by default on a 3GS-class device
@property (nonatomic) bool loops;

- (void)play;
- (void)stop;

@end

#endif
