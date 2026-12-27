#import <UIKit/UIKit.h>

// One chat: message bubbles with replies, photos and files, the input bar with the camera button,
// "печатает…" and the online status under the name.
@interface KXChatController : UIViewController

- (instancetype)initWithPeer:(NSString *)peer;

@end
