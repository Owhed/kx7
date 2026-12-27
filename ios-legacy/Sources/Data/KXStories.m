#import "KXStories.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"

NSString *const KXStoriesChangedNotification = @"KXStoriesChangedNotification";

@implementation KXStories {
    NSMutableDictionary *_byPeer;    // peer key -> peerStories
    NSMutableDictionary *_maxRead;   // peer key -> NSNumber
    bool _loading;
}

+ (instancetype)shared {
    static KXStories *stories = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stories = [[KXStories alloc] init];
    });
    return stories;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _byPeer = [[NSMutableDictionary alloc] init];
        _maxRead = [[NSMutableDictionary alloc] init];
        _peerStories = @[];
    }
    return self;
}

- (void)clear {
    [_byPeer removeAllObjects];
    [_maxRead removeAllObjects];
    _peerStories = @[];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXStoriesChangedNotification object:self];
}

- (void)putUsers:(NSArray *)users chats:(NSArray *)chats {
    KXStore *store = [KXStore shared];
    [store putUsers:users];
    [store putChats:chats];
}

- (void)reload {
    if (_loading) {
        return;
    }
    _loading = true;
    [[KXNetwork shared] call:@"stories.getAllStories" args:@{} completion:^(KXTLObject *result, MTRpcError *error) {
        self->_loading = false;
        if (![result is:@"stories.allStories"]) {
            if (error != nil) {
                NSLog(@"[kx7] getAllStories failed: %@", error.errorDescription);
            }
            return;
        }
        [self putUsers:[result array:@"users"] chats:[result array:@"chats"]];
        [self->_byPeer removeAllObjects];
        for (KXTLObject *peerStories in [result array:@"peer_stories"]) {
            [self putPeerStories:peerStories];
        }
        [self rebuild];
    }];
}

- (void)putPeerStories:(KXTLObject *)peerStories {
    NSString *peer = KXPeerKeyFromPeer([peerStories object:@"peer"]);
    if (peer == nil) {
        return;
    }
    NSArray *items = [self activeItems:[peerStories array:@"stories"]];
    if (items.count == 0) {
        [_byPeer removeObjectForKey:peer];
        return;
    }
    _byPeer[peer] = [peerStories withFields:@{@"stories": items}];
    int32_t maxRead = [peerStories int32:@"max_read_id"];
    if (maxRead > [_maxRead[peer] intValue]) {
        _maxRead[peer] = @(maxRead);
    }
}

- (NSArray *)activeItems:(NSArray *)items {
    int32_t now = [[KXNetwork shared] serverTime];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    for (KXTLObject *item in items) {
        if ([item is:@"storyItemDeleted"]) {
            continue;
        }
        int32_t expires = [item int32:@"expire_date"];
        if (expires != 0 && expires < now && ![item flag:@"pinned"]) {
            continue;
        }
        [result addObject:item];
    }
    [result sortUsingComparator:^NSComparisonResult(KXTLObject *a, KXTLObject *b) {
        return [@([a int32:@"id"]) compare:@([b int32:@"id"])];
    }];
    return result;
}

- (void)rebuild {
    NSArray *peers = [_byPeer allKeys];
    int64_t me = 0;
    for (NSString *peer in peers) {
        if (KXPeerKeyKind(peer) == 'u' && [[[KXStore shared] userWithId:KXPeerKeyId(peer)] flag:@"self"]) {
            me = KXPeerKeyId(peer);
        }
    }
    NSArray *sorted = [peers sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        // own stories first, then unread, then the newest
        bool aMe = KXPeerKeyKind(a) == 'u' && KXPeerKeyId(a) == me;
        bool bMe = KXPeerKeyKind(b) == 'u' && KXPeerKeyId(b) == me;
        if (aMe != bMe) {
            return aMe ? NSOrderedAscending : NSOrderedDescending;
        }
        bool aUnread = [self peerHasUnread:a], bUnread = [self peerHasUnread:b];
        if (aUnread != bUnread) {
            return aUnread ? NSOrderedAscending : NSOrderedDescending;
        }
        int32_t aDate = [[[self storiesForPeer:a] lastObject] int32:@"date"];
        int32_t bDate = [[[self storiesForPeer:b] lastObject] int32:@"date"];
        return [@(bDate) compare:@(aDate)];
    }];
    NSMutableArray *list = [[NSMutableArray alloc] init];
    for (NSString *peer in sorted) {
        [list addObject:_byPeer[peer]];
    }
    _peerStories = list;
    [[NSNotificationCenter defaultCenter] postNotificationName:KXStoriesChangedNotification object:self];
}

- (NSArray *)storiesForPeer:(NSString *)peer {
    return [_byPeer[peer] array:@"stories"] ?: @[];
}

- (int32_t)maxReadIdForPeer:(NSString *)peer {
    return [_maxRead[peer] intValue];
}

- (bool)peerHasUnread:(NSString *)peer {
    return [[[self storiesForPeer:peer] lastObject] int32:@"id"] > [self maxReadIdForPeer:peer];
}

- (void)applyUpdate:(KXTLObject *)update {
    NSString *peer = KXPeerKeyFromPeer([update object:@"peer"]);
    if (peer == nil) {
        return;
    }
    if ([update is:@"updateReadStories"]) {
        if ([update int32:@"max_id"] > [_maxRead[peer] intValue]) {
            _maxRead[peer] = update[@"max_id"];
        }
    } else if ([update is:@"updateStory"]) {
        KXTLObject *story = [update object:@"story"];
        int32_t storyId = [story int32:@"id"];
        NSMutableArray *items = [[self storiesForPeer:peer] mutableCopy];
        NSUInteger index = [items indexOfObjectPassingTest:^BOOL(KXTLObject *item, __unused NSUInteger i, __unused BOOL *stop) {
            return [item int32:@"id"] == storyId;
        }];
        if (index != NSNotFound) {
            [items removeObjectAtIndex:index];
        }
        if (![story is:@"storyItemDeleted"]) {
            // a min item keeps the fields of the full one we already have
            [items addObject:story];
        }
        KXTLObject *peerStories = _byPeer[peer] ?: [KXTLObject objectWithPredicate:@"peerStories" fields:@{@"peer": update[@"peer"], @"stories": @[]}];
        [self putPeerStories:[peerStories withFields:@{@"stories": items}]];
    }
    [self rebuild];
}

- (void)markReadPeer:(NSString *)peer maxId:(int32_t)maxId {
    if (maxId <= [self maxReadIdForPeer:peer]) {
        return;
    }
    _maxRead[peer] = @(maxId);
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer != nil) {
        [[KXNetwork shared] call:@"stories.readStories" args:@{@"peer": inputPeer, @"max_id": @(maxId)} completion:nil];
    }
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rebuild) object:nil];
    [self performSelector:@selector(rebuild) withObject:nil afterDelay:0.3];
}

- (void)loadStoriesForPeer:(NSString *)peer completion:(void (^)(NSArray *))completion {
    NSArray *items = [self storiesForPeer:peer];
    NSMutableArray *missing = [[NSMutableArray alloc] init];
    for (KXTLObject *item in items) {
        if (![item is:@"storyItem"] || [item flag:@"min"]) {
            [missing addObject:item[@"id"]];
        }
    }
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (missing.count == 0 || inputPeer == nil) {
        completion(items);
        return;
    }
    [[KXNetwork shared] call:@"stories.getStoriesByID" args:@{@"peer": inputPeer, @"id": missing} completion:^(KXTLObject *result, __unused MTRpcError *error) {
        if ([result is:@"stories.stories"]) {
            [self putUsers:[result array:@"users"] chats:[result array:@"chats"]];
            NSMutableDictionary *full = [[NSMutableDictionary alloc] init];
            for (KXTLObject *story in [result array:@"stories"]) {
                full[story[@"id"]] = story;
            }
            NSMutableArray *merged = [[NSMutableArray alloc] init];
            for (KXTLObject *item in [self storiesForPeer:peer]) {
                [merged addObject:full[item[@"id"]] ?: item];
            }
            KXTLObject *peerStories = self->_byPeer[peer];
            if (peerStories != nil) {
                self->_byPeer[peer] = [peerStories withFields:@{@"stories": [self activeItems:merged]}];
            }
        }
        completion([self storiesForPeer:peer]);
    }];
}

@end
