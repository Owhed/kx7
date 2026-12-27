#import <UIKit/UIKit.h>

// Records a video message (a round video): the front camera where there is one (iPod touch 4G), the back camera on
// the 3GS; up to 60 s; cropped to a 320x320 MP4 and handed to KXAccount to send.
@interface KXRoundRecorderController : UIViewController
- (instancetype)initWithPeer:(NSString *)peer;
+ (bool)isAvailable;
@end
