#import <Foundation/Foundation.h>

@class KXTLObject;

// Names, input peers and short texts for the UI
@interface KXPeers : NSObject

+ (NSString *)titleForPeer:(NSString *)peer;
+ (NSString *)nameOfUser:(KXTLObject *)user;
+ (KXTLObject *)inputPeerForPeer:(NSString *)peer;      // nil when the access hash is unknown
+ (KXTLObject *)inputUserForUserId:(int64_t)userId;
+ (KXTLObject *)inputChannelForPeer:(NSString *)peer;
+ (bool)isChannelBroadcast:(NSString *)peer;             // a channel (not a supergroup)
+ (bool)canWriteToPeer:(NSString *)peer;

// "Фото", "Голосовое сообщение", the text, a service action...
+ (NSString *)previewTextForMessage:(KXTLObject *)message;
+ (NSString *)serviceTextForMessage:(KXTLObject *)message;
+ (NSString *)senderNameOfMessage:(KXTLObject *)message; // nil for private chats and channel posts

// "был(а) недавно", "в сети", "12 участников"
+ (NSString *)statusTextForPeer:(NSString *)peer;

+ (NSString *)shortDateString:(int32_t)date;             // 12:05 / вчера / 12.03.25
+ (NSString *)timeString:(int32_t)date;                  // 12:05

@end
