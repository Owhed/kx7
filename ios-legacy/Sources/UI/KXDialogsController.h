#import <UIKit/UIKit.h>

// The chat list: avatar, name, last message, time, unread count; pull to refresh, more on scroll.
@interface KXDialogsController : UITableViewController
@end

// The contact list (contacts.getContacts), sorted by name, with search.
@interface KXContactsController : UITableViewController
@end

// One row with a round avatar, a title and a subtitle; used by the chat and contact lists.
@interface KXPeerCell : UITableViewCell
@property (nonatomic, strong) NSString *peer;
@property (nonatomic, strong, readonly) UIImageView *avatarView;
@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UILabel *subtitleLabel;
@property (nonatomic, strong, readonly) UILabel *dateLabel;
@property (nonatomic, strong, readonly) UIImageView *badgeView;
@property (nonatomic, strong, readonly) UILabel *badgeLabel;
@property (nonatomic, strong, readonly) UIImageView *stateView;
@property (nonatomic) CGFloat avatarSide;
- (void)loadAvatar;
@end
