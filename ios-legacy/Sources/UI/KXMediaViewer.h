#import <UIKit/UIKit.h>

@class KXTLObject;

// Full-screen photos with zoom, videos in the system player, other files in Quick Look / "Open in".
@interface KXMediaViewer : NSObject

+ (UIImage *)playIcon;
+ (void)showPhoto:(KXTLObject *)photo thumbnail:(UIImage *)thumbnail from:(UIViewController *)controller;
+ (void)showImage:(UIImage *)image from:(UIViewController *)controller;
+ (void)openDocument:(KXTLObject *)document from:(UIViewController *)controller completion:(void (^)(void))completion;
+ (void)savePhoto:(KXTLObject *)photo;

@end
