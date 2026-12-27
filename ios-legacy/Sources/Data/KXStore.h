#import <Foundation/Foundation.h>

@class KXTLObject;

// A chat in the chat list
@interface KXDialog : NSObject
@property (nonatomic, strong) NSString *peer;          // "u123", "c123" (basic group), "h123" (channel)
@property (nonatomic) int32_t topMessageId;
@property (nonatomic) int32_t topDate;
@property (nonatomic) int32_t unreadCount;
@property (nonatomic) int32_t readInboxMaxId;
@property (nonatomic) int32_t readOutboxMaxId;
@property (nonatomic) bool pinned;
@property (nonatomic) int32_t pinnedOrder;             // higher first
@end

extern NSString *const KXDialogsChangedNotification;     // object: nil
extern NSString *const KXMessagesChangedNotification;    // userInfo: @"peer"
extern NSString *const KXPeersChangedNotification;       // users or chats changed

// Peer keys
NSString *KXPeerKeyFromPeer(KXTLObject *peer);           // Peer (peerUser/peerChat/peerChannel)
NSString *KXPeerKeyForUser(int64_t userId);
int64_t KXPeerKeyId(NSString *peer);
unichar KXPeerKeyKind(NSString *peer);                   // 'u', 'c', 'h'

// The local copy of the account's chats: SQLite in Library/kx7, objects kept as TL bytes. Main thread only.
@interface KXStore : NSObject

+ (instancetype)shared;

- (void)open;
- (void)wipe; // logging out

// users and chats (chat, chatForbidden, channel, channelForbidden), from any answer
- (void)putUsers:(NSArray *)users;
- (void)putChats:(NSArray *)chats;
- (KXTLObject *)userWithId:(int64_t)userId;
- (KXTLObject *)chatForPeer:(NSString *)peer;            // the chat or channel object of a "c"/"h" peer

// messages
- (void)putMessages:(NSArray *)messages;                 // Message objects; messageEmpty is skipped
- (KXTLObject *)messageWithId:(int32_t)messageId peer:(NSString *)peer;
- (NSArray *)messagesForPeer:(NSString *)peer beforeId:(int32_t)beforeId limit:(int)limit; // newest first
// Going back down a long chat: the id after the next `count` messages starting with `fromId`, or 0 when there are fewer
- (int32_t)messageIdAfterCount:(int)count fromId:(int32_t)fromId peer:(NSString *)peer;
- (NSArray *)localMessagesForPeer:(NSString *)peer;      // not yet sent (negative ids), oldest first
- (void)deleteMessageIds:(NSArray *)ids peer:(NSString *)peer;
- (void)deleteMessageIdsFromAnyPrivateChat:(NSArray *)ids; // updateDeleteMessages names no chat
- (NSString *)peerOfMessageId:(int32_t)messageId;        // for users and basic groups (one id space)

// dialogs
- (NSArray *)dialogs;                                    // pinned first, then by date
- (int)unreadDialogCount;                                // among the ones dialogs returns
- (KXDialog *)dialogForPeer:(NSString *)peer;
- (void)putDialog:(KXDialog *)dialog;
- (void)removeDialogForPeer:(NSString *)peer;
- (void)removeAllDialogs;

// key-value
- (void)storeValue:(id)value forKey:(NSString *)key;      // NSNumber, NSString, NSData
- (id)storedValueForKey:(NSString *)key;

// batches inside one transaction
- (void)transaction:(void (^)(void))block;

@end
