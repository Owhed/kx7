#import <Foundation/Foundation.h>

@class KXTLObject;
@class MTRpcError;

extern NSString *const KXAccountStateChangedNotification;   // logged in / out
extern NSString *const KXSyncStateChangedNotification;
extern NSString *const KXTypingNotification;                // userInfo: peer, userId
extern NSString *const KXOutgoingStateChangedNotification;  // userInfo: peer

// The logged in account: login state, the update sync (pts/qts/date/seq, getDifference), sending and reading.
// Main thread only.
@interface KXAccount : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) int64_t userId;          // 0 when logged out
@property (nonatomic, readonly) bool isLoggedIn;
@property (nonatomic, readonly) bool isSyncing;
@property (nonatomic, readonly) bool hasMoreDialogs;
@property (nonatomic, readonly) bool isLoadingDialogs;
@property (nonatomic, strong) NSString *visiblePeer;     // the open chat: its new messages are not counted unread

- (void)start;                                           // on launch
- (void)didLoginWithAuthorization:(KXTLObject *)authorization;
- (void)logout;
- (void)logoutLocally;

- (void)loadMoreDialogs;
- (void)reloadDialogs;

// Outgoing messages that are still being sent or failed: negative local ids.
- (bool)isPendingMessage:(KXTLObject *)message;
- (bool)isFailedMessage:(KXTLObject *)message;
- (void)sendText:(NSString *)text toPeer:(NSString *)peer replyTo:(int32_t)replyToId;
- (void)sendPhotoData:(NSData *)jpegData width:(int)width height:(int)height toPeer:(NSString *)peer;
- (void)sendRoundVideoData:(NSData *)mp4Data thumbnail:(NSData *)jpegThumbnail duration:(int)duration side:(int)side toPeer:(NSString *)peer;
- (void)sendVoiceData:(NSData *)oggData duration:(int)duration waveform:(NSData *)waveform toPeer:(NSString *)peer;
- (void)resendMessage:(KXTLObject *)message;
- (void)discardFailedMessage:(KXTLObject *)message;
- (void)deleteMessages:(NSArray *)messageIds peer:(NSString *)peer forEveryone:(bool)forEveryone;

// Newest messages of a chat from the server (offsetId 0) or older ones before offsetId.
- (void)loadHistoryForPeer:(NSString *)peer offsetId:(int32_t)offsetId completion:(void (^)(NSUInteger count, bool reachedEnd))completion;
- (void)markReadPeer:(NSString *)peer maxId:(int32_t)maxId;
- (void)sendTypingToPeer:(NSString *)peer;

@end
