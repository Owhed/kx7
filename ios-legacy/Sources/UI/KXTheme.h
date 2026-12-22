#import <UIKit/UIKit.h>

// The look of the current kx7 (flat white bars, blue accent, green outgoing bubbles), drawn by hand because
// iOS 6 bars are glossy and there are no asset catalogs.
#define KXRGB(hex) [UIColor colorWithRed:((hex >> 16) & 0xff) / 255.0f green:((hex >> 8) & 0xff) / 255.0f blue:(hex & 0xff) / 255.0f alpha:1.0f]

@interface KXTheme : NSObject

+ (UIColor *)accentColor;
+ (UIColor *)textColor;
+ (UIColor *)secondaryTextColor;
+ (UIColor *)separatorColor;
+ (UIColor *)groupedBackgroundColor;
+ (UIColor *)chatBackgroundColor;
+ (UIColor *)incomingBubbleColor;
+ (UIColor *)outgoingBubbleColor;
+ (UIColor *)outgoingSecondaryColor;
+ (UIColor *)unreadBadgeColor;

+ (void)applyAppearance;

// Images drawn in code
+ (UIImage *)imageWithColor:(UIColor *)color size:(CGSize)size;
+ (UIImage *)tabIconNamed:(NSString *)name;         // "chats", "contacts", "settings"
+ (UIImage *)bubbleImageOutgoing:(bool)outgoing;     // stretchable
+ (UIImage *)badgeImageWithColor:(UIColor *)color;   // stretchable pill
+ (UIImage *)checkmarkImageDouble:(bool)isDouble color:(UIColor *)color;
+ (UIImage *)clockImageWithColor:(UIColor *)color;
+ (UIImage *)attachIcon;
+ (UIImage *)sendIcon;
+ (UIImage *)micIcon;
+ (UIImage *)voiceGlyphPlaying:(bool)playing; // white, for the round voice button

+ (UIButton *)filledButtonWithTitle:(NSString *)title;

+ (void)showAlertWithTitle:(NSString *)title message:(NSString *)message;
+ (NSString *)describeError:(NSString *)errorDescription;

@end
