#import "KXProfileController.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXAccount.h"
#import "KXCredits.h"
#import "KXMediaViewer.h"

// A header with a big round avatar, the name and a line under it
@interface KXProfileHeader : UIView
@property (nonatomic, strong) UIButton *avatarButton;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@end

@implementation KXProfileHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        _avatarButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [self addSubview:_avatarButton];
        _nameLabel = [[UILabel alloc] init];
        _nameLabel.font = [UIFont boldSystemFontOfSize:20];
        _nameLabel.backgroundColor = [UIColor clearColor];
        _nameLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_nameLabel];
        _statusLabel = [[UILabel alloc] init];
        _statusLabel.font = [UIFont systemFontOfSize:14];
        _statusLabel.textColor = [KXTheme secondaryTextColor];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_statusLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _avatarButton.frame = CGRectMake(floorf((float)(width - 90) / 2), 18, 90, 90);
    _nameLabel.frame = CGRectMake(16, 116, width - 32, 26);
    _statusLabel.frame = CGRectMake(16, 142, width - 32, 20);
}

@end

static KXProfileHeader *KXMakeHeader(NSString *peer, UITableView *tableView, id target, SEL action) {
    KXProfileHeader *header = [[KXProfileHeader alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 172)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    header.nameLabel.text = [KXPeers titleForPeer:peer];
    header.statusLabel.text = [KXPeers statusTextForPeer:peer];
    __weak UIButton *button = header.avatarButton;
    UIImage *avatar = [[KXFiles shared] avatarForPeer:peer side:90 completion:^(UIImage *image) {
        [button setImage:image forState:UIControlStateNormal];
    }];
    [header.avatarButton setImage:avatar forState:UIControlStateNormal];
    [header.avatarButton addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return header;
}

static void KXOpenAvatar(NSString *peer, UIViewController *controller) {
    KXTLObject *photo = nil;
    if (KXPeerKeyKind(peer) == 'u') {
        photo = [[[KXStore shared] userWithId:KXPeerKeyId(peer)] object:@"photo"];
    } else {
        photo = [[[KXStore shared] chatForPeer:peer] object:@"photo"];
    }
    if (photo == nil || [photo is:@"userProfilePhotoEmpty"] || [photo is:@"chatPhotoEmpty"]) {
        return;
    }
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil) {
        return;
    }
    // the big version of the avatar
    KXTLObject *location = [KXTLObject objectWithPredicate:@"inputPeerPhotoFileLocation" fields:@{@"big": @YES, @"peer": inputPeer, @"photo_id": photo[@"photo_id"] ?: @0}];
    NSString *key = [NSString stringWithFormat:@"avatar_big_%lld", [photo int64:@"photo_id"]];
    [[KXFiles shared] imageForKey:key location:location datacenterId:[photo int32:@"dc_id"] completion:^(UIImage *image) {
        if (image != nil && controller.view.window != nil) {
            [KXMediaViewer showImage:image from:controller];
        }
    }];
}

// --- profile

@implementation KXProfileController {
    NSString *_peer;
    NSMutableArray *_rows; // @[title, value]
    NSString *_about;
}

- (instancetype)initWithPeer:(NSString *)peer {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self != nil) {
        _peer = peer;
        self.title = KXPeerKeyKind(peer) == 'u' ? @"Информация" : ([KXPeers isChannelBroadcast:peer] ? @"Канал" : @"Группа");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [KXTheme groupedBackgroundColor];
    self.tableView.tableHeaderView = KXMakeHeader(_peer, self.tableView, self, @selector(openAvatar));
    [self buildRows];
    [self loadFull];
}

- (void)openAvatar {
    KXOpenAvatar(_peer, self);
}

- (void)buildRows {
    _rows = [[NSMutableArray alloc] init];
    if (KXPeerKeyKind(_peer) == 'u') {
        KXTLObject *user = [[KXStore shared] userWithId:KXPeerKeyId(_peer)];
        NSString *phone = [user string:@"phone"];
        if (phone.length > 0) {
            [_rows addObject:@[@"телефон", [@"+" stringByAppendingString:phone]]];
        }
        NSString *username = [user string:@"username"];
        if (username.length > 0) {
            [_rows addObject:@[@"имя пользователя", [@"@" stringByAppendingString:username]]];
        }
    } else {
        KXTLObject *chat = [[KXStore shared] chatForPeer:_peer];
        NSString *username = [chat string:@"username"];
        if (username.length > 0) {
            [_rows addObject:@[@"ссылка", [@"t.me/" stringByAppendingString:username]]];
        }
        int32_t members = [chat int32:@"participants_count"];
        if (members > 0) {
            [_rows addObject:@[@"участники", [NSString stringWithFormat:@"%d", members]]];
        }
    }
    if (_about.length > 0) {
        [_rows addObject:@[KXPeerKeyKind(_peer) == 'u' ? @"о себе" : @"описание", _about]];
    }
    [self.tableView reloadData];
}

- (void)loadFull {
    unichar kind = KXPeerKeyKind(_peer);
    if (kind == 'u') {
        KXTLObject *inputUser = [KXPeers inputUserForUserId:KXPeerKeyId(_peer)];
        if (inputUser == nil) {
            return;
        }
        [[KXNetwork shared] call:@"users.getFullUser" args:@{@"id": inputUser} completion:^(KXTLObject *result, __unused MTRpcError *error) {
            if (result == nil) {
                return;
            }
            [[KXStore shared] putUsers:[result array:@"users"]];
            self->_about = [[result object:@"full_user"] string:@"about"];
            [self buildRows];
        }];
    } else if (kind == 'h') {
        [[KXNetwork shared] call:@"channels.getFullChannel" args:@{@"channel": [KXPeers inputChannelForPeer:_peer]} completion:^(KXTLObject *result, __unused MTRpcError *error) {
            if (result == nil) {
                return;
            }
            [[KXStore shared] putChats:[result array:@"chats"]];
            self->_about = [[result object:@"full_chat"] string:@"about"];
            [self buildRows];
        }];
    } else {
        [[KXNetwork shared] call:@"messages.getFullChat" args:@{@"chat_id": @(KXPeerKeyId(_peer))} completion:^(KXTLObject *result, __unused MTRpcError *error) {
            if (result == nil) {
                return;
            }
            [[KXStore shared] putUsers:[result array:@"users"]];
            [[KXStore shared] putChats:[result array:@"chats"]];
            self->_about = [[result object:@"full_chat"] string:@"about"];
            [self buildRows];
        }];
    }
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section {
    return _rows.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *value = _rows[indexPath.row][1];
    CGSize size = [value sizeWithFont:[UIFont systemFontOfSize:16] constrainedToSize:CGSizeMake(tableView.bounds.size.width - 60, 2000) lineBreakMode:NSLineBreakByWordWrapping];
    return MAX(56, size.height + 36);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"row"];
        cell.textLabel.font = [UIFont systemFontOfSize:13];
        cell.textLabel.textColor = [KXTheme accentColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:16];
        cell.detailTextLabel.textColor = [UIColor blackColor];
        cell.detailTextLabel.numberOfLines = 0;
        cell.selectionStyle = UITableViewCellSelectionStyleGray;
    }
    cell.textLabel.text = _rows[indexPath.row][0];
    cell.detailTextLabel.text = _rows[indexPath.row][1];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    NSString *value = _rows[indexPath.row][1];
    [UIPasteboard generalPasteboard].string = value;
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    NSString *title = cell.textLabel.text;
    cell.textLabel.text = @"скопировано";
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        cell.textLabel.text = title;
    });
}

@end

// --- settings

@interface KXSettingsController () <UIActionSheetDelegate>
@end

@implementation KXSettingsController

- (instancetype)initWithStyle:(UITableViewStyle)__unused style {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self != nil) {
        self.title = @"Настройки";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Настройки" image:[KXTheme tabIconNamed:@"settings"] tag:2];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(peersChanged:) name:KXPeersChangedNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (NSString *)myPeer {
    return KXPeerKeyForUser([KXAccount shared].userId);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundView = nil;
    self.tableView.backgroundColor = [KXTheme groupedBackgroundColor];
    [self updateHeader];
    KXTLObject *me = [[KXStore shared] userWithId:[KXAccount shared].userId];
    if (me == nil) {
        [[KXNetwork shared] call:@"users.getUsers" args:@{@"id": @[[KXTLObject objectWithPredicate:@"inputUserSelf"]]} completion:^(NSArray *users, __unused MTRpcError *error) {
            if ([users isKindOfClass:[NSArray class]]) {
                [[KXStore shared] putUsers:users];
            }
        }];
    }
}

- (void)peersChanged:(NSNotification *)__unused notification {
    if (self.isViewLoaded) {
        [self updateHeader];
        [self.tableView reloadData];
    }
}

- (void)updateHeader {
    KXProfileHeader *header = KXMakeHeader([self myPeer], self.tableView, self, @selector(openAvatar));
    KXTLObject *me = [[KXStore shared] userWithId:[KXAccount shared].userId];
    NSString *phone = [me string:@"phone"];
    NSString *username = [me string:@"username"];
    NSMutableArray *parts = [[NSMutableArray alloc] init];
    if (phone.length > 0) {
        [parts addObject:[@"+" stringByAppendingString:phone]];
    }
    if (username.length > 0) {
        [parts addObject:[@"@" stringByAppendingString:username]];
    }
    header.statusLabel.text = [parts componentsJoinedByString:@" • "];
    self.tableView.tableHeaderView = header;
}

- (void)openAvatar {
    KXOpenAvatar([self myPeer], self);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)__unused tableView {
    return 3;
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : (section == 1 ? 2 : 1);
}

- (NSString *)tableView:(UITableView *)__unused tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        NSString *version = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
        return [NSString stringWithFormat:@"kx7 %@ для iOS 6 • %@", version, [[UIDevice currentDevice] systemVersion]];
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"setting"];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"setting"];
    }
    cell.textLabel.textAlignment = NSTextAlignmentLeft;
    cell.textLabel.textColor = [UIColor blackColor];
    cell.detailTextLabel.text = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.selectionStyle = UITableViewCellSelectionStyleGray;
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Версия";
            cell.detailTextLabel.text = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        } else {
            cell.textLabel.text = @"Соединение";
            KXConnectionState state = [KXNetwork shared].connectionState;
            cell.detailTextLabel.text = state == KXConnectionStateOnline ? @"в сети" : (state == KXConnectionStateWaitingForNetwork ? @"нет сети" : @"соединение…");
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
        }
    } else if (indexPath.section == 1) {
        cell.textLabel.text = indexPath.row == 0 ? @"Создатель" : @"Создатель идеи";
        cell.detailTextLabel.text = [@"@" stringByAppendingString:indexPath.row == 0 ? KX_CREATOR : KX_IDEA_AUTHOR];
        cell.detailTextLabel.textColor = [KXTheme accentColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text = @"Выйти";
        cell.textLabel.textColor = [UIColor redColor];
        cell.textLabel.textAlignment = NSTextAlignmentCenter;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    if (indexPath.section == 1) {
        KXOpenTelegramUsername(indexPath.row == 0 ? KX_CREATOR : KX_IDEA_AUTHOR);
    } else if (indexPath.section == 2) {
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:@"Выйти из аккаунта на этом устройстве?" delegate:self cancelButtonTitle:@"Отмена" destructiveButtonTitle:@"Выйти" otherButtonTitles:nil];
        [sheet showFromTabBar:self.tabBarController.tabBar];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [[KXAccount shared] logout];
    }
}

@end
