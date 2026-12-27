#import "KXDialogsController.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXAccount.h"
#import "KXChatController.h"
#import "KXStoryViewer.h"
#import "KXStories.h"

@implementation KXPeerCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil) {
        _avatarSide = 52;
        _avatarView = [[UIImageView alloc] init];
        [self.contentView addSubview:_avatarView];
        _titleLabel = [[UILabel alloc] init];
        _titleLabel.font = [UIFont boldSystemFontOfSize:16];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.highlightedTextColor = [UIColor whiteColor];
        [self.contentView addSubview:_titleLabel];
        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.font = [UIFont systemFontOfSize:14];
        _subtitleLabel.textColor = [KXTheme secondaryTextColor];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.highlightedTextColor = [UIColor whiteColor];
        [self.contentView addSubview:_subtitleLabel];
        _dateLabel = [[UILabel alloc] init];
        _dateLabel.font = [UIFont systemFontOfSize:13];
        _dateLabel.textColor = [KXTheme secondaryTextColor];
        _dateLabel.backgroundColor = [UIColor clearColor];
        _dateLabel.textAlignment = NSTextAlignmentRight;
        _dateLabel.highlightedTextColor = [UIColor whiteColor];
        [self.contentView addSubview:_dateLabel];
        _badgeView = [[UIImageView alloc] initWithImage:[KXTheme badgeImageWithColor:[KXTheme unreadBadgeColor]]];
        [self.contentView addSubview:_badgeView];
        _badgeLabel = [[UILabel alloc] init];
        _badgeLabel.font = [UIFont boldSystemFontOfSize:13];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.backgroundColor = [UIColor clearColor];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        [_badgeView addSubview:_badgeLabel];
        _stateView = [[UIImageView alloc] init];
        [self.contentView addSubview:_stateView];
        UIView *selected = [[UIView alloc] init];
        selected.backgroundColor = [KXTheme accentColor];
        self.selectedBackgroundView = selected;
    }
    return self;
}

- (void)setPeer:(NSString *)peer {
    _peer = peer;
    [self loadAvatar];
}

- (void)loadAvatar {
    NSString *peer = _peer;
    if (peer == nil) {
        _avatarView.image = nil;
        return;
    }
    __weak KXPeerCell *weakSelf = self;
    _avatarView.image = [[KXFiles shared] avatarForPeer:peer side:_avatarSide completion:^(UIImage *image) {
        KXPeerCell *cell = weakSelf;
        if (cell != nil && [cell.peer isEqualToString:peer]) {
            cell.avatarView.image = image;
        }
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat side = _avatarSide;
    _avatarView.frame = CGRectMake(10, floorf((float)(size.height - side) / 2), side, side);
    CGFloat x = 10 + side + 10;
    CGFloat right = size.width - 10;
    bool twoLines = _subtitleLabel.numberOfLines != 1;
    CGSize dateSize = [_dateLabel.text ?: @"" sizeWithFont:_dateLabel.font];
    _dateLabel.frame = CGRectMake(right - dateSize.width, 10, dateSize.width, 18);
    CGFloat stateWidth = _stateView.image != nil ? _stateView.image.size.width + 4 : 0;
    _stateView.frame = CGRectMake(right - dateSize.width - stateWidth, 14, _stateView.image.size.width, _stateView.image.size.height);
    if (_subtitleLabel.text.length == 0) {
        _titleLabel.frame = CGRectMake(x, 0, right - x, size.height);
    } else {
        _titleLabel.frame = CGRectMake(x, twoLines ? 8 : 9, right - dateSize.width - stateWidth - 6 - x, 21);
    }
    CGFloat badgeWidth = 0;
    if (!_badgeView.hidden) {
        CGSize badgeSize = [_badgeLabel.text sizeWithFont:_badgeLabel.font];
        badgeWidth = MAX(20, badgeSize.width + 12);
        _badgeView.frame = CGRectMake(right - badgeWidth, twoLines ? 36 : 30, badgeWidth, 20);
        _badgeLabel.frame = _badgeView.bounds;
        badgeWidth += 6;
    }
    _subtitleLabel.frame = CGRectMake(x, twoLines ? 29 : 31, right - badgeWidth - x, twoLines ? 36 : 18);
}

@end

// --- chats

@interface KXDialogsController ()
@end

@implementation KXDialogsController {
    KXStoriesBar *_storiesBar;
    NSArray *_dialogs;
    NSMutableDictionary *_typing; // peer -> date until
    bool _reloadScheduled;
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    self = [super initWithStyle:style];
    if (self != nil) {
        self.title = @"Чаты";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Чаты" image:[KXTheme tabIconNamed:@"chats"] tag:0];
        _typing = [[NSMutableDictionary alloc] init];
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(dialogsChanged:) name:KXDialogsChangedNotification object:nil];
        [center addObserver:self selector:@selector(dialogsChanged:) name:KXPeersChangedNotification object:nil];
        [center addObserver:self selector:@selector(dialogsChanged:) name:KXOutgoingStateChangedNotification object:nil];
        [center addObserver:self selector:@selector(stateChanged:) name:KXConnectionStateChangedNotification object:nil];
        [center addObserver:self selector:@selector(stateChanged:) name:KXSyncStateChangedNotification object:nil];
        [center addObserver:self selector:@selector(typing:) name:KXTypingNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 72;
    self.tableView.separatorColor = [KXTheme separatorColor];
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(refresh) forControlEvents:UIControlEventValueChanged];
    _storiesBar = [[KXStoriesBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 94)];
    _storiesBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _storiesBar.controller = self;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(storiesChanged:) name:KXStoriesChangedNotification object:nil];
    [self storiesChanged:nil];
    [self reload];
    [self stateChanged:nil];
}

- (void)storiesChanged:(NSNotification *)__unused notification {
    [_storiesBar reload];
    UIView *header = [_storiesBar isEmpty] ? nil : _storiesBar;
    if (self.tableView.tableHeaderView != header) {
        self.tableView.tableHeaderView = header;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)refresh {
    [[KXAccount shared] reloadDialogs];
}

- (void)reload {
    _dialogs = [[KXStore shared] dialogs];
    if (self.isViewLoaded) {
        [self.tableView reloadData];
    }
}

- (void)dialogsChanged:(NSNotification *)__unused notification {
    // a busy group sends several a second: redraw once for all that come meanwhile
    if (!_reloadScheduled) {
        _reloadScheduled = true;
        [self performSelector:@selector(reloadAfterChange) withObject:nil afterDelay:0.3];
    }
}

- (void)reloadAfterChange {
    _reloadScheduled = false;
    if (![KXAccount shared].isLoadingDialogs) {
        [self.refreshControl endRefreshing];
    }
    // under an open chat the list is not seen: viewWillAppear reads it again
    if (self.isViewLoaded && self.view.window != nil) {
        [self reload];
    }
    [self updateUnreadBadge];
}

- (void)updateUnreadBadge {
    int unread = [[KXStore shared] unreadDialogCount];
    self.navigationController.tabBarItem.badgeValue = unread > 0 ? [NSString stringWithFormat:@"%d", unread] : nil;
    [UIApplication sharedApplication].applicationIconBadgeNumber = unread;
}

- (void)stateChanged:(NSNotification *)__unused notification {
    KXConnectionState state = [KXNetwork shared].connectionState;
    NSString *title = @"Чаты";
    if (state == KXConnectionStateWaitingForNetwork) {
        title = @"Ожидание сети…";
    } else if (state == KXConnectionStateConnecting) {
        title = @"Соединение…";
    } else if ([KXAccount shared].isSyncing) {
        title = @"Обновление…";
    }
    self.navigationItem.title = title;
}

- (void)typing:(NSNotification *)notification {
    NSString *peer = notification.userInfo[@"peer"];
    if (peer == nil) {
        return;
    }
    _typing[peer] = [NSDate dateWithTimeIntervalSinceNow:6.0];
    [self reloadRowForPeer:peer];
    [self performSelector:@selector(typingEnded:) withObject:peer afterDelay:6.1];
}

- (void)typingEnded:(NSString *)peer {
    NSDate *until = _typing[peer];
    if (until != nil && [until timeIntervalSinceNow] <= 0) {
        [_typing removeObjectForKey:peer];
        [self reloadRowForPeer:peer];
    }
}

- (void)reloadRowForPeer:(NSString *)peer {
    for (NSIndexPath *indexPath in self.tableView.indexPathsForVisibleRows) {
        KXDialog *dialog = _dialogs[indexPath.row];
        if ([dialog.peer isEqualToString:peer]) {
            [self configureCell:(KXPeerCell *)[self.tableView cellForRowAtIndexPath:indexPath] dialog:dialog];
        }
    }
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section {
    return _dialogs.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KXPeerCell *cell = [tableView dequeueReusableCellWithIdentifier:@"dialog"];
    if (cell == nil) {
        cell = [[KXPeerCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"dialog"];
        cell.subtitleLabel.numberOfLines = 2;
    }
    [self configureCell:cell dialog:_dialogs[indexPath.row]];
    if (indexPath.row >= (NSInteger)_dialogs.count - 10) {
        [[KXAccount shared] loadMoreDialogs];
    }
    return cell;
}

- (void)configureCell:(KXPeerCell *)cell dialog:(KXDialog *)dialog {
    KXStore *store = [KXStore shared];
    KXTLObject *message = [store messageWithId:dialog.topMessageId peer:dialog.peer];
    cell.titleLabel.text = [KXPeers titleForPeer:dialog.peer];
    if (![cell.peer isEqualToString:dialog.peer]) {
        cell.peer = dialog.peer;
    } else {
        [cell loadAvatar];
    }
    if (_typing[dialog.peer] != nil) {
        cell.subtitleLabel.text = @"печатает…";
        cell.subtitleLabel.textColor = [KXTheme accentColor];
    } else {
        NSString *preview = message != nil ? [KXPeers previewTextForMessage:message] : @"";
        NSString *sender = message != nil ? [KXPeers senderNameOfMessage:message] : nil;
        if ([message flag:@"out"] && KXPeerKeyKind(dialog.peer) != 'u' && ![message is:@"messageService"]) {
            sender = @"Вы";
        }
        cell.subtitleLabel.text = sender.length > 0 ? [NSString stringWithFormat:@"%@: %@", sender, preview] : preview;
        cell.subtitleLabel.textColor = [KXTheme secondaryTextColor];
    }
    cell.dateLabel.text = dialog.topDate > 0 ? [KXPeers shortDateString:dialog.topDate] : @"";
    cell.badgeView.hidden = dialog.unreadCount <= 0;
    cell.badgeLabel.text = dialog.unreadCount > 999 ? @"999+" : [NSString stringWithFormat:@"%d", dialog.unreadCount];
    UIImage *state = nil;
    if ([message flag:@"out"] && ![message is:@"messageService"]) {
        KXAccount *account = [KXAccount shared];
        if ([account isPendingMessage:message]) {
            state = [KXTheme clockImageWithColor:[KXTheme secondaryTextColor]];
        } else if (![account isFailedMessage:message]) {
            bool read = [message int32:@"id"] <= dialog.readOutboxMaxId;
            state = [KXTheme checkmarkImageDouble:read color:[KXTheme outgoingSecondaryColor]];
        }
    }
    cell.stateView.image = state;
    [cell setNeedsLayout];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    KXDialog *dialog = _dialogs[indexPath.row];
    [self.navigationController pushViewController:[[KXChatController alloc] initWithPeer:dialog.peer] animated:true];
}

@end

// --- contacts

@implementation KXContactsController {
    NSArray *_users;
    NSArray *_shown;
    UISearchBar *_searchBar;
    bool _loaded;
}

- (instancetype)initWithStyle:(UITableViewStyle)style {
    self = [super initWithStyle:style];
    if (self != nil) {
        self.title = @"Контакты";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"Контакты" image:[KXTheme tabIconNamed:@"contacts"] tag:1];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = 56;
    self.tableView.separatorColor = [KXTheme separatorColor];
    _searchBar = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 44)];
    _searchBar.placeholder = @"Поиск";
    _searchBar.delegate = (id<UISearchBarDelegate>)self;
    _searchBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.tableView.tableHeaderView = _searchBar;
    self.refreshControl = [[UIRefreshControl alloc] init];
    [self.refreshControl addTarget:self action:@selector(load) forControlEvents:UIControlEventValueChanged];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_loaded) {
        [self load];
    }
}

- (void)load {
    [[KXNetwork shared] call:@"contacts.getContacts" args:@{@"hash": @0} completion:^(KXTLObject *result, __unused MTRpcError *error) {
        [self.refreshControl endRefreshing];
        if (![result is:@"contacts.contacts"]) {
            return;
        }
        self->_loaded = true;
        NSArray *users = [result array:@"users"];
        [[KXStore shared] putUsers:users];
        self->_users = [users sortedArrayUsingComparator:^NSComparisonResult(KXTLObject *a, KXTLObject *b) {
            return [[KXPeers nameOfUser:a] localizedCaseInsensitiveCompare:[KXPeers nameOfUser:b]];
        }];
        [self filter];
    }];
}

- (void)filter {
    NSString *query = [_searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (query.length == 0) {
        _shown = _users;
    } else {
        NSMutableArray *shown = [[NSMutableArray alloc] init];
        for (KXTLObject *user in _users) {
            NSString *name = [KXPeers nameOfUser:user];
            NSString *username = [user string:@"username"] ?: @"";
            if ([name rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound || [username rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [shown addObject:user];
            }
        }
        _shown = shown;
    }
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)__unused searchBar textDidChange:(NSString *)__unused searchText {
    [self filter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView {
    [_searchBar resignFirstResponder];
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section {
    return _shown.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KXPeerCell *cell = [tableView dequeueReusableCellWithIdentifier:@"contact"];
    if (cell == nil) {
        cell = [[KXPeerCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"contact"];
        cell.avatarSide = 40;
        cell.subtitleLabel.numberOfLines = 1;
        cell.badgeView.hidden = true;
        cell.titleLabel.font = [UIFont systemFontOfSize:17];
    }
    KXTLObject *user = _shown[indexPath.row];
    NSString *peer = KXPeerKeyForUser([user int64:@"id"]);
    cell.titleLabel.text = [KXPeers nameOfUser:user];
    cell.subtitleLabel.text = [KXPeers statusTextForPeer:peer];
    bool online = [[user object:@"status"] is:@"userStatusOnline"];
    cell.subtitleLabel.textColor = online ? [KXTheme accentColor] : [KXTheme secondaryTextColor];
    cell.peer = peer;
    [cell setNeedsLayout];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:true];
    [_searchBar resignFirstResponder];
    KXTLObject *user = _shown[indexPath.row];
    [self.navigationController pushViewController:[[KXChatController alloc] initWithPeer:KXPeerKeyForUser([user int64:@"id"])] animated:true];
}

@end
