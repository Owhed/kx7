#import <Foundation/Foundation.h>

@class KXTLObject;
@class MTRpcError;

typedef NS_ENUM(NSInteger, KXConnectionState) {
    KXConnectionStateWaitingForNetwork,
    KXConnectionStateConnecting,
    KXConnectionStateUpdating,
    KXConnectionStateOnline
};

extern NSString *const KXConnectionStateChangedNotification;
// posted on the main thread when the server says the session is gone (AUTH_KEY_UNREGISTERED and the like)
extern NSString *const KXSessionInvalidatedNotification;

typedef void (^KXRpcCompletion)(id result, MTRpcError *error);

// The connection to Telegram: MtProtoKit with the API keys from Config.plist, one main datacenter, extra
// datacenters for files. Completions run on the main thread.
@interface KXNetwork : NSObject

+ (instancetype)shared;

@property (nonatomic, readonly) NSInteger mainDatacenterId;
@property (nonatomic, readonly) KXConnectionState connectionState;
@property (nonatomic, readonly) int32_t apiId;
@property (nonatomic, strong, readonly) NSString *apiHash;
@property (nonatomic, strong, readonly) id encryptionProvider; // id<EncryptionProvider>
@property (nonatomic, strong, readonly) id keychain; // id<MTKeychain>

// The app went to the background / came back: the socket is closed and opened again.
- (void)pause;
- (void)resume;

// Set by the updates manager: every Updates object the server pushes, on the main thread.
@property (nonatomic, copy) void (^updatesHandler)(KXTLObject *updates);

- (void)start;

// A request on the main datacenter; *_MIGRATE errors move the main datacenter and repeat the request.
- (id)call:(NSString *)method args:(NSDictionary *)args completion:(KXRpcCompletion)completion;
// A request on another datacenter with the authorization copied from the main one (files).
- (id)call:(NSString *)method args:(NSDictionary *)args datacenterId:(NSInteger)datacenterId completion:(KXRpcCompletion)completion;
- (void)cancel:(id)token;

// After logging out: new keys, nothing of the old session left.
- (void)resetSession;

// The unix time on the server's clock
- (int32_t)serverTime;

@end

// "FLOOD_WAIT_X" and the like
static inline NSInteger KXErrorSuffixNumber(NSString *text, NSString *prefix) {
    if ([text hasPrefix:prefix]) {
        return [[text substringFromIndex:prefix.length] integerValue];
    }
    return -1;
}
