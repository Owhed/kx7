#import "KXAccount.h"

#import <Security/SecRandom.h>
#import <MtProtoKit/MTRpcError.h>
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXStories.h"
#import "KXCalls.h"

NSString *const KXAccountStateChangedNotification = @"KXAccountStateChangedNotification";
NSString *const KXSyncStateChangedNotification = @"KXSyncStateChangedNotification";
NSString *const KXTypingNotification = @"KXTypingNotification";
NSString *const KXOutgoingStateChangedNotification = @"KXOutgoingStateChangedNotification";

static NSString *const KXUserIdKey = @"kx7.userId";

static int64_t KXRandomId(void) {
    int64_t value = 0;
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(value), (uint8_t *)&value) != 0) {
        value = ((int64_t)arc4random() << 32) | arc4random();
    }
    return value;
}

// A message being sent: the local copy and what to send again after a failure
@interface KXOutgoing : NSObject
@property (nonatomic, strong) NSString *peer;
@property (nonatomic) int32_t localId;
@property (nonatomic) int64_t randomId;
@property (nonatomic, strong) NSString *method;
@property (nonatomic, strong) NSDictionary *args;       // nil for media: the upload has to run again
@property (nonatomic, strong) NSData *photoData;           // the file to upload (a photo or a document)
@property (nonatomic, strong) NSString *uploadName;
@property (nonatomic, strong) NSString *uploadMime;        // nil: a photo
@property (nonatomic, strong) NSArray *uploadAttributes;
@property (nonatomic) bool failed;
@end

@implementation KXOutgoing
@end

@implementation KXAccount {
    int32_t _pts;
    int32_t _qts;
    int32_t _date;
    int32_t _seq;
    bool _differenceRequested;
    NSMutableDictionary *_outgoingByRandomId;            // randomId -> KXOutgoing
    NSMutableDictionary *_outgoingByLocalId;             // localId -> KXOutgoing
    NSMutableDictionary *_sentIdByRandomId;              // randomId -> server id, from updateMessageID
    int32_t _nextLocalId;
    int32_t _dialogsOffsetDate;
    int32_t _dialogsOffsetId;
    NSString *_dialogsOffsetPeer;
    int32_t _nextPinnedOrder;
    NSDate *_lastTypingSent;
}

+ (instancetype)shared {
    static KXAccount *account = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        account = [[KXAccount alloc] init];
    });
    return account;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _userId = [[[NSUserDefaults standardUserDefaults] objectForKey:KXUserIdKey] longLongValue];
        _outgoingByRandomId = [[NSMutableDictionary alloc] init];
        _outgoingByLocalId = [[NSMutableDictionary alloc] init];
        _sentIdByRandomId = [[NSMutableDictionary alloc] init];
        _nextLocalId = -1;
        _hasMoreDialogs = true;
    }
    return self;
}

- (bool)isLoggedIn {
    return _userId != 0;
}

- (void)start {
    [[KXStore shared] open];
    KXNetwork *network = [KXNetwork shared];
    __weak KXAccount *weakSelf = self;
    network.updatesHandler = ^(KXTLObject *updates) {
        [weakSelf handleUpdates:updates];
    };
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sessionInvalidated:) name:KXSessionInvalidatedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(connectionChanged:) name:KXConnectionStateChangedNotification object:nil];
    [network start];
    if (self.isLoggedIn) {
        [self loadState];
        [self sync];
    }
}

- (void)loadState {
    KXStore *store = [KXStore shared];
    _pts = [[store storedValueForKey:@"pts"] intValue];
    _qts = [[store storedValueForKey:@"qts"] intValue];
    _date = [[store storedValueForKey:@"date"] intValue];
    _seq = [[store storedValueForKey:@"seq"] intValue];
}

- (void)saveState {
    KXStore *store = [KXStore shared];
    [store transaction:^{
        [store storeValue:@(self->_pts) forKey:@"pts"];
        [store storeValue:@(self->_qts) forKey:@"qts"];
        [store storeValue:@(self->_date) forKey:@"date"];
        [store storeValue:@(self->_seq) forKey:@"seq"];
    }];
}

- (void)applyState:(KXTLObject *)state {
    _pts = [state int32:@"pts"];
    _qts = [state int32:@"qts"];
    _date = [state int32:@"date"];
    _seq = [state int32:@"seq"];
    [self saveState];
}

- (void)setSyncing:(bool)syncing {
    if (_isSyncing != syncing) {
        _isSyncing = syncing;
        [[NSNotificationCenter defaultCenter] postNotificationName:KXSyncStateChangedNotification object:self];
    }
}

- (void)connectionChanged:(NSNotification *)__unused notification {
    // after a reconnection the server may have dropped updates: catch up
    if (self.isLoggedIn && [KXNetwork shared].connectionState == KXConnectionStateOnline && _pts != 0) {
        [self requestDifference];
    }
}

- (void)sessionInvalidated:(NSNotification *)notification {
    if (self.isLoggedIn) {
        NSLog(@"[kx7] session invalidated: %@", notification.userInfo[@"error"]);
        [self logoutLocally];
    }
}

// --- login

- (void)didLoginWithAuthorization:(KXTLObject *)authorization {
    KXTLObject *user = [authorization object:@"user"];
    _userId = [user int64:@"id"];
    [[NSUserDefaults standardUserDefaults] setObject:@(_userId) forKey:KXUserIdKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[KXStore shared] wipe];
    if (user != nil) {
        [[KXStore shared] putUsers:@[user]];
    }
    _pts = 0;
    [[NSNotificationCenter defaultCenter] postNotificationName:KXAccountStateChangedNotification object:self];
    [self sync];
}

- (void)logout {
    [[KXNetwork shared] call:@"auth.logOut" args:nil completion:^(__unused id result, __unused MTRpcError *error) {
        [self logoutLocally];
    }];
    // offline the server never answers: do not keep the user waiting
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self logoutLocally];
    });
}

- (void)logoutLocally {
    if (_userId == 0) {
        return;
    }
    _userId = 0;
    _pts = _qts = _date = _seq = 0;
    [_outgoingByLocalId removeAllObjects];
    [_outgoingByRandomId removeAllObjects];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:KXUserIdKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[KXStore shared] wipe];
    [[KXFiles shared] clearCache];
    [[KXStories shared] clear];
    [[KXNetwork shared] resetSession];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXAccountStateChangedNotification object:self];
}

// --- sync

- (void)sync {
    if (_pts == 0) {
        [self setSyncing:true];
        [[KXNetwork shared] call:@"updates.getState" args:nil completion:^(KXTLObject *state, MTRpcError *error) {
            if (state == nil) {
                NSLog(@"[kx7] getState failed: %@", error.errorDescription);
                [self setSyncing:false];
                [self performSelector:@selector(sync) withObject:nil afterDelay:5.0];
                return;
            }
            [self applyState:state];
            [self setSyncing:false];
            [self reloadDialogs];
        }];
    } else {
        if ([[KXStore shared] dialogs].count == 0) {
            [self reloadDialogs];
        }
        [self requestDifference];
    }
}

- (void)requestDifference {
    if (_differenceRequested || !self.isLoggedIn || _pts == 0) {
        return;
    }
    _differenceRequested = true;
    [self setSyncing:true];
    [[KXNetwork shared] call:@"updates.getDifference" args:@{@"pts": @(_pts), @"date": @(_date), @"qts": @(_qts)} completion:^(KXTLObject *difference, MTRpcError *error) {
        self->_differenceRequested = false;
        if (difference == nil) {
            NSLog(@"[kx7] getDifference failed: %@", error.errorDescription);
            [self setSyncing:false];
            if (self.isLoggedIn && error.errorCode != 401) {
                [self performSelector:@selector(requestDifference) withObject:nil afterDelay:5.0];
            }
            return;
        }
        [self applyDifference:difference];
    }];
}

- (void)applyDifference:(KXTLObject *)difference {
    if ([difference is:@"updates.differenceEmpty"]) {
        _date = [difference int32:@"date"];
        _seq = [difference int32:@"seq"];
        [self saveState];
        [self setSyncing:false];
        return;
    }
    if ([difference is:@"updates.differenceTooLong"]) {
        _pts = [difference int32:@"pts"];
        [self saveState];
        [self setSyncing:false];
        [self reloadDialogs];
        return;
    }
    KXStore *store = [KXStore shared];
    [store transaction:^{
        [store putUsers:[difference array:@"users"]];
        [store putChats:[difference array:@"chats"]];
        for (KXTLObject *message in [difference array:@"new_messages"]) {
            [self applyNewMessage:message isNew:true];
        }
        for (KXTLObject *update in [difference array:@"other_updates"]) {
            [self applyUpdate:update checkPts:false];
        }
    }];
    if ([difference is:@"updates.difference"]) {
        [self applyState:[difference object:@"state"]];
        [self setSyncing:false];
    } else if ([difference is:@"updates.differenceSlice"]) {
        [self applyState:[difference object:@"intermediate_state"]];
        _differenceRequested = false;
        [self requestDifference];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
}

// pts of the common message box: applies the update when it is the next one, skips one already seen,
// asks for the difference when one is missing
- (bool)acceptPts:(int32_t)pts count:(int32_t)count {
    if (_pts == 0) {
        return true;
    }
    if (_differenceRequested) {
        return false; // the difference brings it
    }
    if (_pts + count == pts) {
        _pts = pts;
        [self saveState];
        return true;
    }
    if (_pts + count > pts) {
        return false;
    }
    [self requestDifference];
    return false;
}

- (void)handleUpdates:(KXTLObject *)updates {
    if (!self.isLoggedIn) {
        return;
    }
    NSString *p = updates.predicate;
    KXStore *store = [KXStore shared];
    if ([p isEqualToString:@"updatesTooLong"]) {
        [self requestDifference];
    } else if ([p isEqualToString:@"updateShortMessage"] || [p isEqualToString:@"updateShortChatMessage"]) {
        int64_t fromId = [p isEqualToString:@"updateShortMessage"] ? ([updates flag:@"out"] ? _userId : [updates int64:@"user_id"]) : [updates int64:@"from_id"];
        if ([store userWithId:fromId] == nil || ([p isEqualToString:@"updateShortMessage"] && [store userWithId:[updates int64:@"user_id"]] == nil)) {
            [self requestDifference]; // someone we know nothing about yet
            return;
        }
        KXTLObject *peerObject = [p isEqualToString:@"updateShortMessage"]
            ? [KXTLObject objectWithPredicate:@"peerUser" fields:@{@"user_id": updates[@"user_id"]}]
            : [KXTLObject objectWithPredicate:@"peerChat" fields:@{@"chat_id": updates[@"chat_id"]}];
        NSMutableDictionary *fields = [[NSMutableDictionary alloc] init];
        for (NSString *key in @[@"out", @"mentioned", @"media_unread", @"silent", @"id", @"date", @"message", @"fwd_from", @"via_bot_id", @"reply_to", @"entities", @"ttl_period"]) {
            if (updates[key] != nil) {
                fields[key] = updates[key];
            }
        }
        fields[@"peer_id"] = peerObject;
        fields[@"from_id"] = [KXTLObject objectWithPredicate:@"peerUser" fields:@{@"user_id": @(fromId)}];
        KXTLObject *message = [KXTLObject objectWithPredicate:@"message" fields:fields];
        if ([self acceptPts:[updates int32:@"pts"] count:[updates int32:@"pts_count"]]) {
            [self applyNewMessage:message isNew:true];
            [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
        }
    } else if ([p isEqualToString:@"updateShort"]) {
        [self applyUpdate:[updates object:@"update"] checkPts:true];
        [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
    } else if ([p isEqualToString:@"updates"] || [p isEqualToString:@"updatesCombined"]) {
        [store transaction:^{
            [store putUsers:[updates array:@"users"]];
            [store putChats:[updates array:@"chats"]];
            // updateMessageID first: it tells which local message the new one replaces
            for (KXTLObject *update in [updates array:@"updates"]) {
                if ([update is:@"updateMessageID"]) {
                    [self applyUpdate:update checkPts:true];
                }
            }
            for (KXTLObject *update in [updates array:@"updates"]) {
                if (![update is:@"updateMessageID"]) {
                    [self applyUpdate:update checkPts:true];
                }
            }
        }];
        int32_t seq = [updates int32:@"seq"];
        if (seq != 0) {
            _seq = seq;
        }
        int32_t date = [updates int32:@"date"];
        if (date > _date) {
            _date = date;
        }
        [self saveState];
        [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
    }
}

- (void)applyUpdate:(KXTLObject *)update checkPts:(bool)checkPts {
    NSString *p = update.predicate;
    KXStore *store = [KXStore shared];
    if ([p isEqualToString:@"updateNewMessage"]) {
        if (!checkPts || [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]]) {
            [self applyNewMessage:[update object:@"message"] isNew:true];
        }
    } else if ([p isEqualToString:@"updateNewChannelMessage"]) {
        // channels have their own pts; kx7 keeps no per-channel state and takes them as they come
        [self applyNewMessage:[update object:@"message"] isNew:true];
    } else if ([p isEqualToString:@"updateMessageID"]) {
        _sentIdByRandomId[update[@"random_id"]] = update[@"id"];
    } else if ([p isEqualToString:@"updateEditMessage"]) {
        if (!checkPts || [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]]) {
            [self applyNewMessage:[update object:@"message"] isNew:false];
        }
    } else if ([p isEqualToString:@"updateEditChannelMessage"]) {
        [self applyNewMessage:[update object:@"message"] isNew:false];
    } else if ([p isEqualToString:@"updateDeleteMessages"]) {
        if (!checkPts || [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]]) {
            [store deleteMessageIdsFromAnyPrivateChat:[update array:@"messages"]];
        }
    } else if ([p isEqualToString:@"updateDeleteChannelMessages"]) {
        [store deleteMessageIds:[update array:@"messages"] peer:[NSString stringWithFormat:@"h%lld", [update int64:@"channel_id"]]];
    } else if ([p isEqualToString:@"updateReadHistoryInbox"]) {
        if (!checkPts || [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]]) {
            [self applyReadInbox:KXPeerKeyFromPeer([update object:@"peer"]) maxId:[update int32:@"max_id"] stillUnread:[update int32:@"still_unread_count"]];
        }
    } else if ([p isEqualToString:@"updateReadChannelInbox"]) {
        [self applyReadInbox:[NSString stringWithFormat:@"h%lld", [update int64:@"channel_id"]] maxId:[update int32:@"max_id"] stillUnread:[update int32:@"still_unread_count"]];
    } else if ([p isEqualToString:@"updateReadHistoryOutbox"]) {
        if (!checkPts || [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]]) {
            [self applyReadOutbox:KXPeerKeyFromPeer([update object:@"peer"]) maxId:[update int32:@"max_id"]];
        }
    } else if ([p isEqualToString:@"updateReadChannelOutbox"]) {
        [self applyReadOutbox:[NSString stringWithFormat:@"h%lld", [update int64:@"channel_id"]] maxId:[update int32:@"max_id"]];
    } else if ([p isEqualToString:@"updateUserStatus"]) {
        KXTLObject *user = [store userWithId:[update int64:@"user_id"]];
        if (user != nil && update[@"status"] != nil) {
            [store putUsers:@[[user withFields:@{@"status": update[@"status"]}]]];
        }
    } else if ([p isEqualToString:@"updateUserName"]) {
        KXTLObject *user = [store userWithId:[update int64:@"user_id"]];
        if (user != nil) {
            [store putUsers:@[[user withFields:@{@"first_name": update[@"first_name"] ?: @"", @"last_name": update[@"last_name"] ?: @""}]]];
        }
    } else if ([p isEqualToString:@"updateUserTyping"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:KXTypingNotification object:self userInfo:@{@"peer": KXPeerKeyForUser([update int64:@"user_id"]), @"userId": update[@"user_id"]}];
    } else if ([p isEqualToString:@"updateChatUserTyping"]) {
        NSString *from = KXPeerKeyFromPeer([update object:@"from_id"]);
        [[NSNotificationCenter defaultCenter] postNotificationName:KXTypingNotification object:self userInfo:@{@"peer": [NSString stringWithFormat:@"c%lld", [update int64:@"chat_id"]], @"userId": @(KXPeerKeyId(from))}];
    } else if ([p isEqualToString:@"updateChannelUserTyping"]) {
        NSString *from = KXPeerKeyFromPeer([update object:@"from_id"]);
        [[NSNotificationCenter defaultCenter] postNotificationName:KXTypingNotification object:self userInfo:@{@"peer": [NSString stringWithFormat:@"h%lld", [update int64:@"channel_id"]], @"userId": @(KXPeerKeyId(from))}];
    } else if ([p isEqualToString:@"updateStory"] || [p isEqualToString:@"updateReadStories"]) {
        [[KXStories shared] applyUpdate:update];
    } else if ([p isEqualToString:@"updatePhoneCall"]) {
        [[KXCalls shared] applyUpdate:update];
    } else if ([p isEqualToString:@"updateChannel"]) {
        // left or joined a channel, or its rights changed: the next getDialogs shows it
    } else if ([p isEqualToString:@"updateDialogPinned"]) {
        NSString *peer = KXPeerKeyFromPeer([[update object:@"peer"] object:@"peer"]);
        KXDialog *dialog = peer != nil ? [store dialogForPeer:peer] : nil;
        if (dialog != nil) {
            dialog.pinned = [update flag:@"pinned"];
            dialog.pinnedOrder = dialog.pinned ? ++_nextPinnedOrder + 1000 : 0;
            [store putDialog:dialog];
        }
    } else if (checkPts && update[@"pts"] != nil && update[@"pts_count"] != nil && ![p hasPrefix:@"updateChannel"] && ![p hasPrefix:@"updateEditChannel"]) {
        // another update of the common box that kx7 does not show: keep the pts in step
        [self acceptPts:[update int32:@"pts"] count:[update int32:@"pts_count"]];
    }
}

- (void)applyNewMessage:(KXTLObject *)message isNew:(bool)isNew {
    if (message == nil || [message is:@"messageEmpty"]) {
        return;
    }
    NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
    if (peer == nil) {
        return;
    }
    KXStore *store = [KXStore shared];
    int32_t messageId = [message int32:@"id"];
    // the server copy of a message we sent: drop the local one
    for (KXOutgoing *outgoing in [_outgoingByRandomId allValues]) {
        NSNumber *sentId = _sentIdByRandomId[@(outgoing.randomId)];
        if (sentId != nil && [sentId intValue] == messageId && [outgoing.peer isEqualToString:peer]) {
            [self forgetOutgoing:outgoing];
        }
    }
    [store putMessages:@[message]];
    KXDialog *dialog = [store dialogForPeer:peer];
    bool incoming = ![message flag:@"out"];
    if (dialog == nil) {
        dialog = [[KXDialog alloc] init];
        dialog.peer = peer;
    }
    if (messageId >= dialog.topMessageId || dialog.topMessageId < 0) {
        dialog.topMessageId = messageId;
        dialog.topDate = [message int32:@"date"];
    }
    if (isNew && incoming && messageId > dialog.readInboxMaxId) {
        if ([peer isEqualToString:_visiblePeer]) {
            // the chat is open: read at once
            [self markReadPeer:peer maxId:messageId];
        } else {
            dialog.unreadCount += 1;
        }
    }
    [store putDialog:dialog];
}

- (void)applyReadInbox:(NSString *)peer maxId:(int32_t)maxId stillUnread:(int32_t)stillUnread {
    KXDialog *dialog = peer != nil ? [[KXStore shared] dialogForPeer:peer] : nil;
    if (dialog == nil) {
        return;
    }
    dialog.readInboxMaxId = MAX(dialog.readInboxMaxId, maxId);
    dialog.unreadCount = stillUnread;
    [[KXStore shared] putDialog:dialog];
}

- (void)applyReadOutbox:(NSString *)peer maxId:(int32_t)maxId {
    KXDialog *dialog = peer != nil ? [[KXStore shared] dialogForPeer:peer] : nil;
    if (dialog == nil) {
        return;
    }
    dialog.readOutboxMaxId = MAX(dialog.readOutboxMaxId, maxId);
    [[KXStore shared] putDialog:dialog];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXMessagesChangedNotification object:nil userInfo:@{@"peer": peer}];
}

// --- dialogs

- (void)reloadDialogs {
    [[KXStories shared] reload];
    _dialogsOffsetDate = 0;
    _dialogsOffsetId = 0;
    _dialogsOffsetPeer = nil;
    _hasMoreDialogs = true;
    _isLoadingDialogs = false;
    [self loadDialogsReplacing:true];
}

- (void)loadMoreDialogs {
    if (_hasMoreDialogs && !_isLoadingDialogs) {
        [self loadDialogsReplacing:false];
    }
}

- (void)loadDialogsReplacing:(bool)replacing {
    if (!self.isLoggedIn || _isLoadingDialogs) {
        return;
    }
    _isLoadingDialogs = true;
    KXTLObject *offsetPeer = _dialogsOffsetPeer != nil ? [KXPeers inputPeerForPeer:_dialogsOffsetPeer] : nil;
    NSDictionary *args = @{
        @"offset_date": @(_dialogsOffsetDate),
        @"offset_id": @(_dialogsOffsetId),
        @"offset_peer": offsetPeer ?: [KXTLObject objectWithPredicate:@"inputPeerEmpty"],
        @"limit": @(replacing ? 40 : 60),
        @"hash": @0
    };
    [[KXNetwork shared] call:@"messages.getDialogs" args:args completion:^(KXTLObject *result, MTRpcError *error) {
        self->_isLoadingDialogs = false;
        if (result == nil) {
            NSLog(@"[kx7] getDialogs failed: %@", error.errorDescription);
            [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
            return;
        }
        [self applyDialogs:result replacing:replacing];
    }];
}

- (void)applyDialogs:(KXTLObject *)result replacing:(bool)replacing {
    if ([result is:@"messages.dialogsNotModified"]) {
        return;
    }
    KXStore *store = [KXStore shared];
    NSArray *dialogs = [result array:@"dialogs"];
    NSMutableDictionary *messagesByKey = [[NSMutableDictionary alloc] init];
    for (KXTLObject *message in [result array:@"messages"]) {
        NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
        if (peer != nil) {
            messagesByKey[[NSString stringWithFormat:@"%@_%d", peer, [message int32:@"id"]]] = message;
        }
    }
    __block KXTLObject *lastMessage = nil;
    __block NSString *lastPeer = nil;
    [store transaction:^{
        if (replacing) {
            [store removeAllDialogs];
            self->_nextPinnedOrder = 0;
        }
        [store putUsers:[result array:@"users"]];
        [store putChats:[result array:@"chats"]];
        [store putMessages:[result array:@"messages"]];
        int32_t pinnedOrder = 1000;
        for (KXTLObject *item in dialogs) {
            if (![item is:@"dialog"]) {
                continue; // dialogFolder (archive) is not shown
            }
            NSString *peer = KXPeerKeyFromPeer([item object:@"peer"]);
            if (peer == nil) {
                continue;
            }
            KXDialog *dialog = [[KXDialog alloc] init];
            dialog.peer = peer;
            dialog.topMessageId = [item int32:@"top_message"];
            KXTLObject *top = messagesByKey[[NSString stringWithFormat:@"%@_%d", peer, dialog.topMessageId]];
            dialog.topDate = [top int32:@"date"];
            dialog.unreadCount = [item int32:@"unread_count"];
            dialog.readInboxMaxId = [item int32:@"read_inbox_max_id"];
            dialog.readOutboxMaxId = [item int32:@"read_outbox_max_id"];
            dialog.pinned = [item flag:@"pinned"];
            dialog.pinnedOrder = dialog.pinned ? pinnedOrder-- : 0;
            [store putDialog:dialog];
            if (top != nil) {
                lastMessage = top;
                lastPeer = peer;
            }
        }
    }];
    if ([result is:@"messages.dialogs"] || dialogs.count == 0 || lastMessage == nil) {
        _hasMoreDialogs = false;
    } else {
        _hasMoreDialogs = true;
        _dialogsOffsetDate = [lastMessage int32:@"date"];
        _dialogsOffsetId = [lastMessage int32:@"id"];
        _dialogsOffsetPeer = lastPeer;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
}

// --- history

- (void)loadHistoryForPeer:(NSString *)peer offsetId:(int32_t)offsetId completion:(void (^)(NSUInteger, bool))completion {
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil) {
        if (completion != nil) {
            completion(0, true);
        }
        return;
    }
    int limit = 40;
    NSDictionary *args = @{@"peer": inputPeer, @"offset_id": @(offsetId), @"offset_date": @0, @"add_offset": @0, @"limit": @(limit), @"max_id": @0, @"min_id": @0, @"hash": @0};
    [[KXNetwork shared] call:@"messages.getHistory" args:args completion:^(KXTLObject *result, MTRpcError *error) {
        if (result == nil) {
            NSLog(@"[kx7] getHistory failed: %@", error.errorDescription);
            if (completion != nil) {
                completion(0, false);
            }
            return;
        }
        KXStore *store = [KXStore shared];
        NSArray *messages = [result array:@"messages"];
        [store transaction:^{
            [store putUsers:[result array:@"users"]];
            [store putChats:[result array:@"chats"]];
            [store putMessages:messages];
        }];
        if (completion != nil) {
            completion(messages.count, messages.count < (NSUInteger)limit);
        }
    }];
}

- (void)markReadPeer:(NSString *)peer maxId:(int32_t)maxId {
    if (peer == nil || maxId <= 0) {
        return;
    }
    KXStore *store = [KXStore shared];
    KXDialog *dialog = [store dialogForPeer:peer];
    if (dialog != nil) {
        if (dialog.readInboxMaxId >= maxId && dialog.unreadCount == 0) {
            return;
        }
        dialog.readInboxMaxId = MAX(dialog.readInboxMaxId, maxId);
        dialog.unreadCount = 0;
        [store putDialog:dialog];
        [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
    }
    if (KXPeerKeyKind(peer) == 'h') {
        [[KXNetwork shared] call:@"channels.readHistory" args:@{@"channel": [KXPeers inputChannelForPeer:peer], @"max_id": @(maxId)} completion:nil];
    } else {
        KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
        if (inputPeer == nil) {
            return;
        }
        [[KXNetwork shared] call:@"messages.readHistory" args:@{@"peer": inputPeer, @"max_id": @(maxId)} completion:^(KXTLObject *affected, __unused MTRpcError *error) {
            if (affected != nil) {
                [self acceptPts:[affected int32:@"pts"] count:[affected int32:@"pts_count"]];
            }
        }];
    }
}

- (void)sendTypingToPeer:(NSString *)peer {
    if (_lastTypingSent != nil && [[NSDate date] timeIntervalSinceDate:_lastTypingSent] < 5.0) {
        return;
    }
    _lastTypingSent = [NSDate date];
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer != nil) {
        [[KXNetwork shared] call:@"messages.setTyping" args:@{@"peer": inputPeer, @"action": [KXTLObject objectWithPredicate:@"sendMessageTypingAction"]} completion:nil];
    }
}

// --- sending

- (bool)isPendingMessage:(KXTLObject *)message {
    int32_t messageId = [message int32:@"id"];
    return messageId < 0 && _outgoingByLocalId[@(messageId)] != nil && ![_outgoingByLocalId[@(messageId)] failed];
}

- (bool)isFailedMessage:(KXTLObject *)message {
    int32_t messageId = [message int32:@"id"];
    return messageId < 0 && (_outgoingByLocalId[@(messageId)] == nil || [_outgoingByLocalId[@(messageId)] failed]);
}

- (KXTLObject *)localMessageWithId:(int32_t)localId peer:(NSString *)peer text:(NSString *)text media:(KXTLObject *)media replyTo:(int32_t)replyToId {
    NSMutableDictionary *fields = [@{
        @"out": @YES,
        @"id": @(localId),
        @"peer_id": [self peerObjectForPeer:peer],
        @"from_id": [KXTLObject objectWithPredicate:@"peerUser" fields:@{@"user_id": @(_userId)}],
        @"date": @([[KXNetwork shared] serverTime]),
        @"message": text ?: @""
    } mutableCopy];
    if (media != nil) {
        fields[@"media"] = media;
    }
    if (replyToId > 0) {
        fields[@"reply_to"] = [KXTLObject objectWithPredicate:@"messageReplyHeader" fields:@{@"reply_to_msg_id": @(replyToId)}];
    }
    return [KXTLObject objectWithPredicate:@"message" fields:fields];
}

- (KXTLObject *)peerObjectForPeer:(NSString *)peer {
    unichar kind = KXPeerKeyKind(peer);
    NSNumber *peerId = @(KXPeerKeyId(peer));
    if (kind == 'u') {
        return [KXTLObject objectWithPredicate:@"peerUser" fields:@{@"user_id": peerId}];
    } else if (kind == 'c') {
        return [KXTLObject objectWithPredicate:@"peerChat" fields:@{@"chat_id": peerId}];
    }
    return [KXTLObject objectWithPredicate:@"peerChannel" fields:@{@"channel_id": peerId}];
}

- (void)putLocalMessage:(KXTLObject *)message peer:(NSString *)peer {
    KXStore *store = [KXStore shared];
    [store putMessages:@[message]];
    KXDialog *dialog = [store dialogForPeer:peer];
    if (dialog == nil) {
        dialog = [[KXDialog alloc] init];
        dialog.peer = peer;
    }
    dialog.topMessageId = [message int32:@"id"];
    dialog.topDate = [message int32:@"date"];
    [store putDialog:dialog];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
}

- (void)sendText:(NSString *)text toPeer:(NSString *)peer replyTo:(int32_t)replyToId {
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil || text.length == 0) {
        return;
    }
    KXOutgoing *outgoing = [[KXOutgoing alloc] init];
    outgoing.peer = peer;
    outgoing.localId = _nextLocalId--;
    outgoing.randomId = KXRandomId();
    outgoing.method = @"messages.sendMessage";
    NSMutableDictionary *args = [@{@"peer": inputPeer, @"message": text, @"random_id": @(outgoing.randomId)} mutableCopy];
    if (replyToId > 0) {
        args[@"reply_to"] = [KXTLObject objectWithPredicate:@"inputReplyToMessage" fields:@{@"reply_to_msg_id": @(replyToId)}];
    }
    outgoing.args = args;
    _outgoingByLocalId[@(outgoing.localId)] = outgoing;
    _outgoingByRandomId[@(outgoing.randomId)] = outgoing;
    [self putLocalMessage:[self localMessageWithId:outgoing.localId peer:peer text:text media:nil replyTo:replyToId] peer:peer];
    [self performOutgoing:outgoing];
}

- (void)sendPhotoData:(NSData *)jpegData width:(int)width height:(int)height toPeer:(NSString *)peer {
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil || jpegData == nil) {
        return;
    }
    KXOutgoing *outgoing = [[KXOutgoing alloc] init];
    outgoing.peer = peer;
    outgoing.localId = _nextLocalId--;
    outgoing.randomId = KXRandomId();
    outgoing.method = @"messages.sendMedia";
    outgoing.photoData = jpegData;
    _outgoingByLocalId[@(outgoing.localId)] = outgoing;
    _outgoingByRandomId[@(outgoing.randomId)] = outgoing;
    // the local copy shows the picture from the cache under a local key
    NSString *localKey = [NSString stringWithFormat:@"local_%lld", outgoing.randomId];
    [[KXFiles shared] storeData:jpegData forKey:localKey];
    KXTLObject *size = [KXTLObject objectWithPredicate:@"photoSize" fields:@{@"type": localKey, @"w": @(width), @"h": @(height), @"size": @(jpegData.length)}];
    KXTLObject *photo = [KXTLObject objectWithPredicate:@"photo" fields:@{@"id": @(outgoing.randomId), @"access_hash": @0, @"file_reference": [NSData data], @"date": @0, @"sizes": @[size], @"dc_id": @0}];
    KXTLObject *media = [KXTLObject objectWithPredicate:@"messageMediaPhoto" fields:@{@"photo": photo}];
    [self putLocalMessage:[self localMessageWithId:outgoing.localId peer:peer text:@"" media:media replyTo:0] peer:peer];
    [self performOutgoing:outgoing];
}

- (void)sendRoundVideoData:(NSData *)mp4Data thumbnail:(NSData *)jpegThumbnail duration:(int)duration side:(int)side toPeer:(NSString *)peer {
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil || mp4Data == nil) {
        return;
    }
    KXOutgoing *outgoing = [[KXOutgoing alloc] init];
    outgoing.peer = peer;
    outgoing.localId = _nextLocalId--;
    outgoing.randomId = KXRandomId();
    outgoing.method = @"messages.sendMedia";
    outgoing.photoData = mp4Data;
    outgoing.uploadName = @"video.mp4";
    outgoing.uploadMime = @"video/mp4";
    KXTLObject *attribute = [KXTLObject objectWithPredicate:@"documentAttributeVideo" fields:@{@"round_message": @YES, @"supports_streaming": @YES, @"duration": @((double)duration), @"w": @(side), @"h": @(side)}];
    outgoing.uploadAttributes = @[attribute];
    _outgoingByLocalId[@(outgoing.localId)] = outgoing;
    _outgoingByRandomId[@(outgoing.randomId)] = outgoing;
    // the local copy plays from the cache: the file under the document's key, the cover under its thumb key
    KXTLObject *thumb = [KXTLObject objectWithPredicate:@"photoSize" fields:@{@"type": @"local", @"w": @(side), @"h": @(side), @"size": @(jpegThumbnail.length)}];
    KXTLObject *document = [KXTLObject objectWithPredicate:@"document" fields:@{
        @"id": @(outgoing.randomId), @"access_hash": @0, @"file_reference": [NSData data], @"date": @0, @"mime_type": @"video/mp4",
        @"size": @(mp4Data.length), @"thumbs": jpegThumbnail != nil ? @[thumb] : @[], @"dc_id": @0, @"attributes": @[attribute]}];
    [[KXFiles shared] storeData:mp4Data forKey:[KXFiles keyForDocument:document]];
    if (jpegThumbnail != nil) {
        [[KXFiles shared] storeData:jpegThumbnail forKey:[NSString stringWithFormat:@"docthumb_%lld_local", outgoing.randomId]];
    }
    KXTLObject *media = [KXTLObject objectWithPredicate:@"messageMediaDocument" fields:@{@"document": document}];
    [self putLocalMessage:[self localMessageWithId:outgoing.localId peer:peer text:@"" media:media replyTo:0] peer:peer];
    [self performOutgoing:outgoing];
}

- (void)sendVoiceData:(NSData *)oggData duration:(int)duration waveform:(NSData *)waveform toPeer:(NSString *)peer {
    if ([KXPeers inputPeerForPeer:peer] == nil || oggData == nil) {
        return;
    }
    KXOutgoing *outgoing = [[KXOutgoing alloc] init];
    outgoing.peer = peer;
    outgoing.localId = _nextLocalId--;
    outgoing.randomId = KXRandomId();
    outgoing.method = @"messages.sendMedia";
    outgoing.photoData = oggData;
    outgoing.uploadName = @"voice.ogg";
    outgoing.uploadMime = @"audio/ogg";
    NSMutableDictionary *fields = [@{@"voice": @YES, @"duration": @(duration)} mutableCopy];
    if (waveform != nil) {
        fields[@"waveform"] = waveform;
    }
    KXTLObject *attribute = [KXTLObject objectWithPredicate:@"documentAttributeAudio" fields:fields];
    outgoing.uploadAttributes = @[attribute];
    _outgoingByLocalId[@(outgoing.localId)] = outgoing;
    _outgoingByRandomId[@(outgoing.randomId)] = outgoing;
    // the local copy plays from the cache, under the document's key
    KXTLObject *document = [KXTLObject objectWithPredicate:@"document" fields:@{
        @"id": @(outgoing.randomId), @"access_hash": @0, @"file_reference": [NSData data], @"date": @0, @"mime_type": @"audio/ogg",
        @"size": @(oggData.length), @"thumbs": @[], @"dc_id": @0, @"attributes": @[attribute]}];
    [[KXFiles shared] storeData:oggData forKey:[KXFiles keyForDocument:document]];
    KXTLObject *media = [KXTLObject objectWithPredicate:@"messageMediaDocument" fields:@{@"document": document, @"voice": @YES}];
    [self putLocalMessage:[self localMessageWithId:outgoing.localId peer:peer text:@"" media:media replyTo:0] peer:peer];
    [self performOutgoing:outgoing];
}

- (void)performOutgoing:(KXOutgoing *)outgoing {
    outgoing.failed = false;
    [[NSNotificationCenter defaultCenter] postNotificationName:KXOutgoingStateChangedNotification object:self userInfo:@{@"peer": outgoing.peer}];
    if (outgoing.photoData != nil && outgoing.args == nil) {
        [[KXFiles shared] uploadData:outgoing.photoData name:outgoing.uploadName ?: @"photo.jpg" completion:^(KXTLObject *inputFile) {
            if (inputFile == nil) {
                [self outgoingFailed:outgoing];
                return;
            }
            KXTLObject *inputPeer = [KXPeers inputPeerForPeer:outgoing.peer];
            if (inputPeer == nil) {
                [self outgoingFailed:outgoing];
                return;
            }
            KXTLObject *media = outgoing.uploadMime == nil
                ? [KXTLObject objectWithPredicate:@"inputMediaUploadedPhoto" fields:@{@"file": inputFile}]
                : [KXTLObject objectWithPredicate:@"inputMediaUploadedDocument" fields:@{@"file": inputFile, @"mime_type": outgoing.uploadMime, @"attributes": outgoing.uploadAttributes ?: @[]}];
            outgoing.args = @{
                @"peer": inputPeer,
                @"media": media,
                @"message": @"",
                @"random_id": @(outgoing.randomId)
            };
            [self performOutgoing:outgoing];
        }];
        return;
    }
    [[KXNetwork shared] call:outgoing.method args:outgoing.args completion:^(KXTLObject *updates, MTRpcError *error) {
        if (updates == nil) {
            NSLog(@"[kx7] send failed: %@", error.errorDescription);
            if (outgoing.photoData != nil && [error.errorDescription hasPrefix:@"FILE_"]) {
                outgoing.args = nil; // upload again
            }
            [self outgoingFailed:outgoing];
            return;
        }
        if ([updates is:@"updateShortSentMessage"]) {
            KXTLObject *local = [[KXStore shared] messageWithId:outgoing.localId peer:outgoing.peer];
            NSMutableDictionary *changes = [@{@"id": updates[@"id"], @"date": updates[@"date"]} mutableCopy];
            if (updates[@"media"] != nil) {
                changes[@"media"] = updates[@"media"];
            }
            if (updates[@"entities"] != nil) {
                changes[@"entities"] = updates[@"entities"];
            }
            [self forgetOutgoing:outgoing];
            if (local != nil && [self acceptPts:[updates int32:@"pts"] count:[updates int32:@"pts_count"]]) {
                [self applyNewMessage:[local withFields:changes] isNew:false];
            } else if (local != nil) {
                [self applyNewMessage:[local withFields:changes] isNew:false];
            }
            [[NSNotificationCenter defaultCenter] postNotificationName:KXDialogsChangedNotification object:nil];
        } else {
            [self handleUpdates:updates];
            // in case the answer had no updateMessageID for it
            if (self->_outgoingByLocalId[@(outgoing.localId)] != nil && self->_sentIdByRandomId[@(outgoing.randomId)] != nil) {
                [self forgetOutgoing:outgoing];
            }
        }
    }];
}

- (void)outgoingFailed:(KXOutgoing *)outgoing {
    outgoing.failed = true;
    [[NSNotificationCenter defaultCenter] postNotificationName:KXOutgoingStateChangedNotification object:self userInfo:@{@"peer": outgoing.peer}];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXMessagesChangedNotification object:nil userInfo:@{@"peer": outgoing.peer}];
}

- (void)forgetOutgoing:(KXOutgoing *)outgoing {
    [_outgoingByLocalId removeObjectForKey:@(outgoing.localId)];
    [_outgoingByRandomId removeObjectForKey:@(outgoing.randomId)];
    [_sentIdByRandomId removeObjectForKey:@(outgoing.randomId)];
    [[KXStore shared] deleteMessageIds:@[@(outgoing.localId)] peer:outgoing.peer];
    if (outgoing.photoData != nil) {
        // the picture stays in the cache under the server's photo once it is downloaded again
        outgoing.photoData = nil;
    }
}

- (void)resendMessage:(KXTLObject *)message {
    KXOutgoing *outgoing = _outgoingByLocalId[@([message int32:@"id"])];
    if (outgoing != nil) {
        [self performOutgoing:outgoing];
    } else {
        // left from an earlier launch: send the text again
        NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
        NSString *text = [message string:@"message"];
        [[KXStore shared] deleteMessageIds:@[message[@"id"]] peer:peer];
        if (text.length > 0) {
            [self sendText:text toPeer:peer replyTo:0];
        }
    }
}

- (void)discardFailedMessage:(KXTLObject *)message {
    NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
    KXOutgoing *outgoing = _outgoingByLocalId[@([message int32:@"id"])];
    if (outgoing != nil) {
        [self forgetOutgoing:outgoing];
    } else {
        [[KXStore shared] deleteMessageIds:@[message[@"id"]] peer:peer];
    }
}

- (void)deleteMessages:(NSArray *)messageIds peer:(NSString *)peer forEveryone:(bool)forEveryone {
    if (messageIds.count == 0) {
        return;
    }
    [[KXStore shared] deleteMessageIds:messageIds peer:peer];
    if (KXPeerKeyKind(peer) == 'h') {
        [[KXNetwork shared] call:@"channels.deleteMessages" args:@{@"channel": [KXPeers inputChannelForPeer:peer], @"id": messageIds} completion:nil];
    } else {
        NSMutableDictionary *args = [@{@"id": messageIds} mutableCopy];
        if (forEveryone) {
            args[@"revoke"] = @YES;
        }
        [[KXNetwork shared] call:@"messages.deleteMessages" args:args completion:^(KXTLObject *affected, __unused MTRpcError *error) {
            if (affected != nil) {
                [self acceptPts:[affected int32:@"pts"] count:[affected int32:@"pts_count"]];
            }
        }];
    }
}

@end
