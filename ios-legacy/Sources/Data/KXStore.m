#import "KXStore.h"

#import <sqlite3.h>
#import "KXTL.h"

NSString *const KXDialogsChangedNotification = @"KXDialogsChangedNotification";
NSString *const KXMessagesChangedNotification = @"KXMessagesChangedNotification";
NSString *const KXPeersChangedNotification = @"KXPeersChangedNotification";

@implementation KXDialog
@end

NSString *KXPeerKeyForUser(int64_t userId) {
    return [NSString stringWithFormat:@"u%lld", userId];
}

NSString *KXPeerKeyFromPeer(KXTLObject *peer) {
    if ([peer is:@"peerUser"]) {
        return [NSString stringWithFormat:@"u%lld", [peer int64:@"user_id"]];
    } else if ([peer is:@"peerChat"]) {
        return [NSString stringWithFormat:@"c%lld", [peer int64:@"chat_id"]];
    } else if ([peer is:@"peerChannel"]) {
        return [NSString stringWithFormat:@"h%lld", [peer int64:@"channel_id"]];
    }
    return nil;
}

int64_t KXPeerKeyId(NSString *peer) {
    return peer.length > 1 ? [[peer substringFromIndex:1] longLongValue] : 0;
}

unichar KXPeerKeyKind(NSString *peer) {
    return peer.length > 0 ? [peer characterAtIndex:0] : 0;
}

static NSString *KXChatKeyForObject(KXTLObject *chat) {
    int64_t chatId = [chat int64:@"id"];
    if ([chat is:@"channel"] || [chat is:@"channelForbidden"]) {
        return [NSString stringWithFormat:@"h%lld", chatId];
    }
    return [NSString stringWithFormat:@"c%lld", chatId];
}

@implementation KXStore {
    sqlite3 *_db;
    NSCache *_userCache;
    NSCache *_chatCache;
    NSCache *_messageCache; // parsed messages by peer and id, as they are in the database
    int _transactionDepth;
}

+ (instancetype)shared {
    static KXStore *store = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        store = [[KXStore alloc] init];
    });
    return store;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _userCache = [[NSCache alloc] init];
        _userCache.countLimit = 500;
        _chatCache = [[NSCache alloc] init];
        _chatCache.countLimit = 300;
        _messageCache = [[NSCache alloc] init];
        _messageCache.countLimit = 600; // more than an open chat shows (KXMaxMessages), or each reload would parse it all
    }
    return self;
}

- (NSString *)path {
    NSString *library = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, true) firstObject];
    NSString *directory = [library stringByAppendingPathComponent:@"kx7"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:nil];
    return [directory stringByAppendingPathComponent:@"data.sqlite"];
}

- (void)exec:(NSString *)sql {
    char *error = NULL;
    if (sqlite3_exec(_db, [sql UTF8String], NULL, NULL, &error) != SQLITE_OK) {
        NSLog(@"[kx7] sqlite: %s in %@", error, sql);
        sqlite3_free(error);
    }
}

- (void)open {
    if (_db != NULL) {
        return;
    }
    if (sqlite3_open([[self path] UTF8String], &_db) != SQLITE_OK) {
        NSLog(@"[kx7] cannot open the database");
        _db = NULL;
        return;
    }
    [self exec:@"PRAGMA journal_mode=WAL"];
    [self exec:@"PRAGMA synchronous=NORMAL"];
    [self exec:@"CREATE TABLE IF NOT EXISTS users (id INTEGER PRIMARY KEY, data BLOB)"];
    [self exec:@"CREATE TABLE IF NOT EXISTS chats (peer TEXT PRIMARY KEY, data BLOB)"];
    [self exec:@"CREATE TABLE IF NOT EXISTS messages (peer TEXT, id INTEGER, date INTEGER, data BLOB, PRIMARY KEY (peer, id))"];
    // updateDeleteMessages names only ids: without the index each one read the whole table
    [self exec:@"CREATE INDEX IF NOT EXISTS messages_id ON messages (id)"];
    [self exec:@"CREATE TABLE IF NOT EXISTS dialogs (peer TEXT PRIMARY KEY, top_id INTEGER, top_date INTEGER, unread INTEGER, read_in INTEGER, read_out INTEGER, pinned INTEGER, pinned_order INTEGER)"];
    [self exec:@"CREATE TABLE IF NOT EXISTS kv (key TEXT PRIMARY KEY, value BLOB)"];
}

- (void)wipe {
    [self open];
    [self exec:@"DELETE FROM users"];
    [self exec:@"DELETE FROM chats"];
    [self exec:@"DELETE FROM messages"];
    [self exec:@"DELETE FROM dialogs"];
    [self exec:@"DELETE FROM kv"];
    [_userCache removeAllObjects];
    [_chatCache removeAllObjects];
    [_messageCache removeAllObjects];
}

- (sqlite3_stmt *)prepare:(NSString *)sql {
    sqlite3_stmt *statement = NULL;
    if (sqlite3_prepare_v2(_db, [sql UTF8String], -1, &statement, NULL) != SQLITE_OK) {
        NSLog(@"[kx7] sqlite prepare: %s in %@", sqlite3_errmsg(_db), sql);
        return NULL;
    }
    return statement;
}

static void KXBindBlob(sqlite3_stmt *statement, int index, NSData *data) {
    sqlite3_bind_blob(statement, index, data.bytes, (int)data.length, SQLITE_TRANSIENT);
}

static void KXBindText(sqlite3_stmt *statement, int index, NSString *text) {
    sqlite3_bind_text(statement, index, [text UTF8String], -1, SQLITE_TRANSIENT);
}

static NSData *KXColumnBlob(sqlite3_stmt *statement, int index) {
    const void *bytes = sqlite3_column_blob(statement, index);
    int length = sqlite3_column_bytes(statement, index);
    return bytes != NULL ? [NSData dataWithBytes:bytes length:(NSUInteger)length] : nil;
}

static NSString *KXColumnText(sqlite3_stmt *statement, int index) {
    const unsigned char *text = sqlite3_column_text(statement, index);
    return text != NULL ? [NSString stringWithUTF8String:(const char *)text] : nil;
}

- (void)transaction:(void (^)(void))block {
    [self open];
    if (_transactionDepth == 0) {
        [self exec:@"BEGIN"];
    }
    _transactionDepth++;
    block();
    _transactionDepth--;
    if (_transactionDepth == 0) {
        [self exec:@"COMMIT"];
    }
}

// --- users and chats

- (void)putUsers:(NSArray *)users {
    if (users.count == 0) {
        return;
    }
    [self transaction:^{
        sqlite3_stmt *statement = [self prepare:@"INSERT OR REPLACE INTO users (id, data) VALUES (?, ?)"];
        for (KXTLObject *user in users) {
            if (![user isKindOfClass:[KXTLObject class]] || ![user is:@"user"]) {
                continue;
            }
            KXTLObject *stored = user;
            // a "min" user lacks the access hash and some fields: keep what we knew
            if ([user flag:@"min"]) {
                KXTLObject *existing = [self userWithId:[user int64:@"id"]];
                if (existing != nil) {
                    NSMutableDictionary *merged = [existing.fields mutableCopy];
                    for (NSString *key in @[@"first_name", @"last_name", @"username", @"photo", @"status"]) {
                        if (user[key] != nil) {
                            merged[key] = user[key];
                        }
                    }
                    stored = [existing withFields:merged];
                }
            }
            NSData *data = [stored serialize];
            if (data == nil) {
                continue;
            }
            sqlite3_bind_int64(statement, 1, [stored int64:@"id"]);
            KXBindBlob(statement, 2, data);
            sqlite3_step(statement);
            sqlite3_reset(statement);
            [self->_userCache setObject:stored forKey:@([stored int64:@"id"])];
        }
        sqlite3_finalize(statement);
    }];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXPeersChangedNotification object:nil];
}

- (void)putChats:(NSArray *)chats {
    if (chats.count == 0) {
        return;
    }
    [self transaction:^{
        sqlite3_stmt *statement = [self prepare:@"INSERT OR REPLACE INTO chats (peer, data) VALUES (?, ?)"];
        for (KXTLObject *chat in chats) {
            if (![chat isKindOfClass:[KXTLObject class]] || [chat is:@"chatEmpty"]) {
                continue;
            }
            NSString *key = KXChatKeyForObject(chat);
            KXTLObject *stored = chat;
            if ([chat is:@"channel"] && [chat flag:@"min"]) {
                KXTLObject *existing = [self chatForPeer:key];
                if (existing != nil && existing[@"access_hash"] != nil) {
                    stored = [chat withFields:@{@"access_hash": existing[@"access_hash"]}];
                }
            }
            NSData *data = [stored serialize];
            if (data == nil) {
                continue;
            }
            KXBindText(statement, 1, key);
            KXBindBlob(statement, 2, data);
            sqlite3_step(statement);
            sqlite3_reset(statement);
            [self->_chatCache setObject:stored forKey:key];
        }
        sqlite3_finalize(statement);
    }];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXPeersChangedNotification object:nil];
}

- (KXTLObject *)userWithId:(int64_t)userId {
    KXTLObject *cached = [_userCache objectForKey:@(userId)];
    if (cached != nil) {
        return cached;
    }
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT data FROM users WHERE id = ?"];
    sqlite3_bind_int64(statement, 1, userId);
    KXTLObject *user = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        user = [KXTLObject parse:KXColumnBlob(statement, 0)];
    }
    sqlite3_finalize(statement);
    if (user != nil) {
        [_userCache setObject:user forKey:@(userId)];
    }
    return user;
}

- (KXTLObject *)chatForPeer:(NSString *)peer {
    if (peer == nil) {
        return nil;
    }
    KXTLObject *cached = [_chatCache objectForKey:peer];
    if (cached != nil) {
        return cached;
    }
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT data FROM chats WHERE peer = ?"];
    KXBindText(statement, 1, peer);
    KXTLObject *chat = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        chat = [KXTLObject parse:KXColumnBlob(statement, 0)];
    }
    sqlite3_finalize(statement);
    if (chat != nil) {
        [_chatCache setObject:chat forKey:peer];
    }
    return chat;
}

// --- messages

static NSString *KXMessageKey(NSString *peer, int32_t messageId) {
    return [NSString stringWithFormat:@"%@_%d", peer, messageId];
}

// Parsing is the slow part of reading a chat, so a row is parsed only when it is not in memory
- (KXTLObject *)messageFromStatement:(sqlite3_stmt *)statement idColumn:(int)idColumn dataColumn:(int)dataColumn peer:(NSString *)peer {
    NSString *key = KXMessageKey(peer, sqlite3_column_int(statement, idColumn));
    KXTLObject *message = [_messageCache objectForKey:key];
    if (message == nil) {
        message = [KXTLObject parse:KXColumnBlob(statement, dataColumn)];
        if (message != nil) {
            [_messageCache setObject:message forKey:key];
        }
    }
    return message;
}

- (void)putMessages:(NSArray *)messages {
    if (messages.count == 0) {
        return;
    }
    NSMutableSet *peers = [[NSMutableSet alloc] init];
    [self transaction:^{
        sqlite3_stmt *statement = [self prepare:@"INSERT OR REPLACE INTO messages (peer, id, date, data) VALUES (?, ?, ?, ?)"];
        for (KXTLObject *message in messages) {
            if (![message isKindOfClass:[KXTLObject class]] || [message is:@"messageEmpty"]) {
                continue;
            }
            NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
            NSData *data = [message serialize];
            if (peer == nil || data == nil) {
                continue;
            }
            [self->_messageCache removeObjectForKey:KXMessageKey(peer, [message int32:@"id"])];
            KXBindText(statement, 1, peer);
            sqlite3_bind_int(statement, 2, [message int32:@"id"]);
            sqlite3_bind_int(statement, 3, [message int32:@"date"]);
            KXBindBlob(statement, 4, data);
            sqlite3_step(statement);
            sqlite3_reset(statement);
            [peers addObject:peer];
        }
        sqlite3_finalize(statement);
    }];
    for (NSString *peer in peers) {
        [[NSNotificationCenter defaultCenter] postNotificationName:KXMessagesChangedNotification object:nil userInfo:@{@"peer": peer}];
    }
}

- (KXTLObject *)messageWithId:(int32_t)messageId peer:(NSString *)peer {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT id, data FROM messages WHERE peer = ? AND id = ?"];
    KXBindText(statement, 1, peer);
    sqlite3_bind_int(statement, 2, messageId);
    KXTLObject *message = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        message = [self messageFromStatement:statement idColumn:0 dataColumn:1 peer:peer];
    }
    sqlite3_finalize(statement);
    return message;
}

- (NSArray *)messagesForPeer:(NSString *)peer beforeId:(int32_t)beforeId limit:(int)limit {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT id, data FROM messages WHERE peer = ? AND id > 0 AND id < ? ORDER BY id DESC LIMIT ?"];
    KXBindText(statement, 1, peer);
    sqlite3_bind_int(statement, 2, beforeId > 0 ? beforeId : INT32_MAX);
    sqlite3_bind_int(statement, 3, limit);
    NSMutableArray *result = [[NSMutableArray alloc] init];
    while (sqlite3_step(statement) == SQLITE_ROW) {
        KXTLObject *message = [self messageFromStatement:statement idColumn:0 dataColumn:1 peer:peer];
        if (message != nil) {
            [result addObject:message];
        }
    }
    sqlite3_finalize(statement);
    return result;
}

- (int32_t)messageIdAfterCount:(int)count fromId:(int32_t)fromId peer:(NSString *)peer {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT id FROM messages WHERE peer = ? AND id >= ? AND id > 0 ORDER BY id ASC LIMIT 1 OFFSET ?"];
    KXBindText(statement, 1, peer);
    sqlite3_bind_int(statement, 2, fromId);
    sqlite3_bind_int(statement, 3, count);
    int32_t result = 0;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        result = sqlite3_column_int(statement, 0);
    }
    sqlite3_finalize(statement);
    return result;
}

- (NSArray *)localMessagesForPeer:(NSString *)peer {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT data FROM messages WHERE peer = ? AND id < 0 ORDER BY id DESC"];
    KXBindText(statement, 1, peer);
    NSMutableArray *result = [[NSMutableArray alloc] init];
    while (sqlite3_step(statement) == SQLITE_ROW) {
        KXTLObject *message = [KXTLObject parse:KXColumnBlob(statement, 0)];
        if (message != nil) {
            [result addObject:message];
        }
    }
    sqlite3_finalize(statement);
    return result;
}

- (void)deleteMessageIds:(NSArray *)ids peer:(NSString *)peer {
    if (ids.count == 0) {
        return;
    }
    [self transaction:^{
        sqlite3_stmt *statement = [self prepare:@"DELETE FROM messages WHERE peer = ? AND id = ?"];
        for (NSNumber *messageId in ids) {
            [self->_messageCache removeObjectForKey:KXMessageKey(peer, [messageId intValue])];
            KXBindText(statement, 1, peer);
            sqlite3_bind_int(statement, 2, [messageId intValue]);
            sqlite3_step(statement);
            sqlite3_reset(statement);
        }
        sqlite3_finalize(statement);
    }];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXMessagesChangedNotification object:nil userInfo:@{@"peer": peer}];
}

- (NSString *)peerOfMessageId:(int32_t)messageId {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT peer FROM messages WHERE id = ? AND (peer LIKE 'u%' OR peer LIKE 'c%') LIMIT 1"];
    sqlite3_bind_int(statement, 1, messageId);
    NSString *peer = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        peer = KXColumnText(statement, 0);
    }
    sqlite3_finalize(statement);
    return peer;
}

- (void)deleteMessageIdsFromAnyPrivateChat:(NSArray *)ids {
    NSMutableDictionary *byPeer = [[NSMutableDictionary alloc] init];
    for (NSNumber *messageId in ids) {
        NSString *peer = [self peerOfMessageId:[messageId intValue]];
        if (peer != nil) {
            NSMutableArray *list = byPeer[peer] ?: [[NSMutableArray alloc] init];
            [list addObject:messageId];
            byPeer[peer] = list;
        }
    }
    [byPeer enumerateKeysAndObjectsUsingBlock:^(NSString *peer, NSArray *list, __unused BOOL *stop) {
        [self deleteMessageIds:list peer:peer];
    }];
}

// --- dialogs

static KXDialog *KXDialogFromRow(sqlite3_stmt *statement) {
    KXDialog *dialog = [[KXDialog alloc] init];
    dialog.peer = KXColumnText(statement, 0);
    dialog.topMessageId = sqlite3_column_int(statement, 1);
    dialog.topDate = sqlite3_column_int(statement, 2);
    dialog.unreadCount = sqlite3_column_int(statement, 3);
    dialog.readInboxMaxId = sqlite3_column_int(statement, 4);
    dialog.readOutboxMaxId = sqlite3_column_int(statement, 5);
    dialog.pinned = sqlite3_column_int(statement, 6) != 0;
    dialog.pinnedOrder = sqlite3_column_int(statement, 7);
    return dialog;
}

- (NSArray *)dialogs {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT peer, top_id, top_date, unread, read_in, read_out, pinned, pinned_order FROM dialogs ORDER BY pinned DESC, pinned_order DESC, top_date DESC LIMIT 500"];
    NSMutableArray *result = [[NSMutableArray alloc] init];
    while (sqlite3_step(statement) == SQLITE_ROW) {
        [result addObject:KXDialogFromRow(statement)];
    }
    sqlite3_finalize(statement);
    return result;
}

- (int)unreadDialogCount {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT COUNT(*) FROM (SELECT unread FROM dialogs ORDER BY pinned DESC, pinned_order DESC, top_date DESC LIMIT 500) WHERE unread > 0"];
    int result = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int(statement, 0) : 0;
    sqlite3_finalize(statement);
    return result;
}

- (KXDialog *)dialogForPeer:(NSString *)peer {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT peer, top_id, top_date, unread, read_in, read_out, pinned, pinned_order FROM dialogs WHERE peer = ?"];
    KXBindText(statement, 1, peer);
    KXDialog *dialog = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        dialog = KXDialogFromRow(statement);
    }
    sqlite3_finalize(statement);
    return dialog;
}

- (void)putDialog:(KXDialog *)dialog {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"INSERT OR REPLACE INTO dialogs (peer, top_id, top_date, unread, read_in, read_out, pinned, pinned_order) VALUES (?, ?, ?, ?, ?, ?, ?, ?)"];
    KXBindText(statement, 1, dialog.peer);
    sqlite3_bind_int(statement, 2, dialog.topMessageId);
    sqlite3_bind_int(statement, 3, dialog.topDate);
    sqlite3_bind_int(statement, 4, dialog.unreadCount);
    sqlite3_bind_int(statement, 5, dialog.readInboxMaxId);
    sqlite3_bind_int(statement, 6, dialog.readOutboxMaxId);
    sqlite3_bind_int(statement, 7, dialog.pinned ? 1 : 0);
    sqlite3_bind_int(statement, 8, dialog.pinnedOrder);
    sqlite3_step(statement);
    sqlite3_finalize(statement);
}

- (void)removeDialogForPeer:(NSString *)peer {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"DELETE FROM dialogs WHERE peer = ?"];
    KXBindText(statement, 1, peer);
    sqlite3_step(statement);
    sqlite3_finalize(statement);
}

- (void)removeAllDialogs {
    [self open];
    [self exec:@"DELETE FROM dialogs"];
}

// --- key-value

- (void)storeValue:(id)value forKey:(NSString *)key {
    [self open];
    if (value == nil) {
        sqlite3_stmt *statement = [self prepare:@"DELETE FROM kv WHERE key = ?"];
        KXBindText(statement, 1, key);
        sqlite3_step(statement);
        sqlite3_finalize(statement);
        return;
    }
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:@[value] format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    sqlite3_stmt *statement = [self prepare:@"INSERT OR REPLACE INTO kv (key, value) VALUES (?, ?)"];
    KXBindText(statement, 1, key);
    KXBindBlob(statement, 2, data);
    sqlite3_step(statement);
    sqlite3_finalize(statement);
}

- (id)storedValueForKey:(NSString *)key {
    [self open];
    sqlite3_stmt *statement = [self prepare:@"SELECT value FROM kv WHERE key = ?"];
    KXBindText(statement, 1, key);
    id value = nil;
    if (sqlite3_step(statement) == SQLITE_ROW) {
        NSData *data = KXColumnBlob(statement, 0);
        NSArray *wrapped = data != nil ? [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil] : nil;
        value = [wrapped isKindOfClass:[NSArray class]] ? [wrapped firstObject] : nil;
    }
    sqlite3_finalize(statement);
    return value;
}

@end
