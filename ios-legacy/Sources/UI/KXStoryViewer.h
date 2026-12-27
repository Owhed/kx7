#import <UIKit/UIKit.h>

// The row of story circles above the chat list
@interface KXStoriesBar : UIView
@property (nonatomic, weak) UIViewController *controller;
- (void)reload;
- (bool)isEmpty;
@end

// Full-screen stories of one peer after another: photos for 5 s, videos to the end; tap right/left for the
// next/previous story, swipe down or ✕ to close.
@interface KXStoryViewController : UIViewController
- (instancetype)initWithPeers:(NSArray *)peers startIndex:(NSUInteger)index;
@end
