#import <UIKit/UIKit.h>

// The info page of a user, group or channel: big avatar, name, status, phone, username, about.
@interface KXProfileController : UITableViewController
- (instancetype)initWithPeer:(NSString *)peer;
@end

// Settings: own profile, version, the two credits (@owhed, @y0kx7), log out.
@interface KXSettingsController : UITableViewController
@end
