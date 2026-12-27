#import "KXNetwork.h"

#import <UIKit/UIKit.h>
#import <MtProtoKit/MtProtoKit.h>
#import <MtProtoKit/MTContext.h>
#import <MtProtoKit/MTProto.h>
#import <MtProtoKit/MTRequest.h>
#import <MtProtoKit/MTRequestMessageService.h>
#import <MtProtoKit/MTRpcError.h>
#import <MtProtoKit/MTApiEnvironment.h>
#import <MtProtoKit/MTDatacenterAddress.h>
#import <MtProtoKit/MTDatacenterAddressSet.h>
#import <MtProtoKit/MTMessageService.h>
#import <MtProtoKit/MTIncomingMessage.h>
#import <MtProtoKit/MTQueue.h>

#import "KXTL.h"
#import "KXKeychain.h"
#import "KXSerialization.h"
#import "KXTomEncryptionProvider.h"

NSString *const KXConnectionStateChangedNotification = @"KXConnectionStateChangedNotification";
NSString *const KXSessionInvalidatedNotification = @"KXSessionInvalidatedNotification";

static NSString *const KXMainDatacenterKey = @"kx7.mainDatacenterId";

// Updates pushed by the server outside of answers to requests
@interface KXUpdateService : NSObject <MTMessageService>
@property (nonatomic, copy) void (^received)(KXTLObject *updates);
@end

@implementation KXUpdateService

- (void)mtProto:(MTProto *)__unused mtProto receivedMessage:(MTIncomingMessage *)message authInfoSelector:(MTDatacenterAuthInfoSelector)__unused authInfoSelector networkType:(int32_t)__unused networkType {
    id body = message.body;
    if ([body isKindOfClass:[KXTLObject class]] && [[(KXTLObject *)body type] isEqualToString:@"Updates"]) {
        void (^received)(KXTLObject *) = self.received;
        if (received != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{
                received(body);
            });
        }
    }
}

@end

@interface KXSession : NSObject <MTProtoDelegate>
@property (nonatomic, strong) MTProto *proto;
@property (nonatomic, strong) MTRequestMessageService *requests;
@property (nonatomic, copy) void (^connectionChanged)(bool connected, bool updating);
@end

@implementation KXSession {
    bool _connected;
    bool _updating;
}

- (void)mtProtoConnectionStateChanged:(MTProto *)__unused mtProto state:(MTProtoConnectionState *)state {
    _connected = state.isConnected;
    [self notify];
}

- (void)mtProtoConnectionContextUpdateStateChanged:(MTProto *)__unused mtProto isUpdatingConnectionContext:(bool)isUpdatingConnectionContext {
    _updating = isUpdatingConnectionContext;
    [self notify];
}

- (void)notify {
    void (^changed)(bool, bool) = self.connectionChanged;
    bool connected = _connected, updating = _updating;
    if (changed != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            changed(connected, updating);
        });
    }
}

@end

@interface KXRequestToken : NSObject
@property (nonatomic, strong) id internalId;
@property (nonatomic, weak) MTRequestMessageService *service;
@property (nonatomic) bool cancelled;
@end

@implementation KXRequestToken
@end

@implementation KXNetwork {
    MTContext *_context;
    KXKeychain *_keychain;
    KXSession *_main;
    NSMutableDictionary *_workers; // datacenter id -> KXSession
    KXUpdateService *_updateService;
    NSString *_keychainPath;
    bool _started;
    bool _paused; // the app is in the background
}

+ (instancetype)shared {
    static KXNetwork *network = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        network = [[KXNetwork alloc] init];
    });
    return network;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        NSDictionary *config = [NSDictionary dictionaryWithContentsOfFile:[[NSBundle mainBundle] pathForResource:@"Config" ofType:@"plist"]];
        _apiId = (int32_t)[config[@"api_id"] intValue];
        _apiHash = config[@"api_hash"] ?: @"";
        _workers = [[NSMutableDictionary alloc] init];
        NSInteger stored = [[NSUserDefaults standardUserDefaults] integerForKey:KXMainDatacenterKey];
        _mainDatacenterId = stored > 0 ? stored : 2;
        NSString *library = [NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, true) firstObject];
        NSString *directory = [library stringByAppendingPathComponent:@"kx7"];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:nil];
        _keychainPath = [directory stringByAppendingPathComponent:@"mtproto.plist"];
        _connectionState = KXConnectionStateConnecting;
    }
    return self;
}

- (MTApiEnvironment *)makeApiEnvironment {
    MTApiEnvironment *environment = [[MTApiEnvironment alloc] initWithDeviceModelName:nil];
    environment.apiId = _apiId;
    environment.langPack = @"ios";
    environment.layer = @(KX_TL_LAYER);
    environment.appVersion = [NSString stringWithFormat:@"kx7 %@ (iOS 6)", [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"]];
    NSString *language = [[NSLocale preferredLanguages] firstObject] ?: @"en";
    return [environment withUpdatedLangPackCode:[language hasPrefix:@"ru"] ? @"ru" : @"en"];
}

- (void)start {
    if (_started) {
        return;
    }
    _started = true;
    _keychain = [[KXKeychain alloc] initWithPath:_keychainPath];
    [self makeContext];
    [self makeMainSession];
}

- (void)makeContext {
    _context = [[MTContext alloc] initWithSerialization:[[KXSerialization alloc] init] encryptionProvider:[[KXTomEncryptionProvider alloc] init] apiEnvironment:[self makeApiEnvironment] isTestingEnvironment:false useTempAuthKeys:false];
    NSDictionary *seeds = @{
        @1: @[@"149.154.175.50"],
        @2: @[@"149.154.167.50", @"95.161.76.100"],
        @3: @[@"149.154.175.100"],
        @4: @[@"149.154.167.91"],
        @5: @[@"149.154.171.5"]
    };
    [seeds enumerateKeysAndObjectsUsingBlock:^(NSNumber *datacenterId, NSArray *ips, __unused BOOL *stop) {
        NSMutableArray *addresses = [[NSMutableArray alloc] init];
        for (NSString *ip in ips) {
            [addresses addObject:[[MTDatacenterAddress alloc] initWithIp:ip port:443 preferForMedia:false restrictToTcp:false cdn:false preferForProxy:false secret:nil]];
        }
        [self->_context setSeedAddressSetForDatacenterWithId:[datacenterId integerValue] seedAddressSet:[[MTDatacenterAddressSet alloc] initWithAddressList:addresses]];
    }];
    _context.keychain = _keychain;
}

- (KXSession *)makeSessionForDatacenter:(NSInteger)datacenterId worker:(bool)worker {
    KXSession *session = [[KXSession alloc] init];
    id requiredAuthToken = nil;
    NSInteger master = 0;
    if (worker && datacenterId != _mainDatacenterId) {
        requiredAuthToken = @(datacenterId);
        master = _mainDatacenterId;
    }
    session.proto = [[MTProto alloc] initWithContext:_context datacenterId:datacenterId usageCalculationInfo:nil requiredAuthToken:requiredAuthToken authTokenMasterDatacenterId:master];
    session.proto.useTempAuthKeys = false;
    session.proto.media = worker;
    session.requests = [[MTRequestMessageService alloc] initWithContext:_context];
    if (worker) {
        session.requests.forceBackgroundRequests = true;
    }
    session.proto.delegate = session;
    [session.proto addMessageService:session.requests];
    // MTProto starts paused: without this nothing is ever sent (the first sign-in hung on "Далее")
    if (!_paused) {
        [session.proto resume];
    }
    return session;
}

- (void)makeMainSession {
    _main = [self makeSessionForDatacenter:_mainDatacenterId worker:false];
    __weak KXNetwork *weakSelf = self;
    _main.connectionChanged = ^(bool connected, bool updating) {
        [weakSelf setConnectionState:connected ? (updating ? KXConnectionStateUpdating : KXConnectionStateOnline) : KXConnectionStateConnecting];
    };
    _updateService = [[KXUpdateService alloc] init];
    _updateService.received = ^(KXTLObject *updates) {
        KXNetwork *strongSelf = weakSelf;
        if (strongSelf.updatesHandler != nil) {
            strongSelf.updatesHandler(updates);
        }
    };
    [_main.proto addMessageService:_updateService];
}

- (void)setConnectionState:(KXConnectionState)connectionState {
    if (_connectionState != connectionState) {
        _connectionState = connectionState;
        [[NSNotificationCenter defaultCenter] postNotificationName:KXConnectionStateChangedNotification object:self];
    }
}

- (void)setMainDatacenterId:(NSInteger)datacenterId {
    if (datacenterId == _mainDatacenterId) {
        return;
    }
    NSLog(@"[kx7] main datacenter %d -> %d", (int)_mainDatacenterId, (int)datacenterId);
    [_main.proto removeMessageService:_updateService];
    [_main.proto stop];
    _mainDatacenterId = datacenterId;
    [[NSUserDefaults standardUserDefaults] setInteger:datacenterId forKey:KXMainDatacenterKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    for (KXSession *worker in [_workers allValues]) {
        [worker.proto stop];
    }
    [_workers removeAllObjects];
    [self makeMainSession];
}

- (KXSession *)workerForDatacenter:(NSInteger)datacenterId {
    KXSession *worker = _workers[@(datacenterId)];
    if (worker == nil) {
        worker = [self makeSessionForDatacenter:datacenterId worker:true];
        _workers[@(datacenterId)] = worker;
    }
    return worker;
}

- (id)call:(NSString *)method args:(NSDictionary *)args completion:(KXRpcCompletion)completion {
    return [self call:method args:args datacenterId:0 completion:completion];
}

- (id)call:(NSString *)method args:(NSDictionary *)args datacenterId:(NSInteger)datacenterId completion:(KXRpcCompletion)completion {
    KXRequestToken *token = [[KXRequestToken alloc] init];
    [self performCall:method args:args datacenterId:datacenterId token:token attempt:0 completion:completion];
    return token;
}

- (void)performCall:(NSString *)method args:(NSDictionary *)args datacenterId:(NSInteger)datacenterId token:(KXRequestToken *)token attempt:(int)attempt completion:(KXRpcCompletion)completion {
    if (!_started) {
        [self start];
    }
    KXTLResponseParser parser = nil;
    NSData *payload = [KXTL function:method args:args parser:&parser];
    if (payload == nil) {
        if (completion != nil) {
            completion(nil, [[MTRpcError alloc] initWithErrorCode:400 errorDescription:@"KX_BAD_REQUEST"]);
        }
        return;
    }
    bool onMain = datacenterId == 0 || datacenterId == _mainDatacenterId;
    KXSession *session = onMain ? _main : [self workerForDatacenter:datacenterId];
    MTRequest *request = [[MTRequest alloc] init];
    [request setPayload:payload metadata:method shortMetadata:method responseParser:^id(NSData *data) {
        return parser(data) ?: [NSNull null];
    }];
    __weak KXNetwork *weakSelf = self;
    request.completed = ^(id result, __unused MTRequestResponseInfo *info, MTRpcError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            KXNetwork *strongSelf = weakSelf;
            if (token.cancelled || strongSelf == nil) {
                return;
            }
            if (error != nil) {
                NSString *text = error.errorDescription ?: @"";
                NSInteger migrateTo = -1;
                for (NSString *prefix in @[@"PHONE_MIGRATE_", @"NETWORK_MIGRATE_", @"USER_MIGRATE_"]) {
                    NSInteger value = KXErrorSuffixNumber(text, prefix);
                    if (value > 0) {
                        migrateTo = value;
                    }
                }
                if (migrateTo > 0 && onMain && attempt < 3) {
                    [strongSelf setMainDatacenterId:migrateTo];
                    [strongSelf performCall:method args:args datacenterId:0 token:token attempt:attempt + 1 completion:completion];
                    return;
                }
                NSInteger fileDatacenter = KXErrorSuffixNumber(text, @"FILE_MIGRATE_");
                if (fileDatacenter > 0 && attempt < 3) {
                    [strongSelf performCall:method args:args datacenterId:fileDatacenter token:token attempt:attempt + 1 completion:completion];
                    return;
                }
                if (error.errorCode == 401 && onMain && ![text isEqualToString:@"SESSION_PASSWORD_NEEDED"]) {
                    [[NSNotificationCenter defaultCenter] postNotificationName:KXSessionInvalidatedNotification object:strongSelf userInfo:@{@"error": text}];
                }
                if (completion != nil) {
                    completion(nil, error);
                }
                return;
            }
            if (completion != nil) {
                completion(result == [NSNull null] ? nil : result, result == [NSNull null] ? [[MTRpcError alloc] initWithErrorCode:500 errorDescription:@"KX_PARSE_FAILED"] : nil);
            }
        });
    };
    token.internalId = request.internalId;
    token.service = session.requests;
    [session.requests addRequest:request];
}

- (void)cancel:(id)token {
    KXRequestToken *requestToken = token;
    if (![requestToken isKindOfClass:[KXRequestToken class]]) {
        return;
    }
    requestToken.cancelled = true;
    if (requestToken.internalId != nil) {
        [requestToken.service removeRequestByInternalId:requestToken.internalId];
    }
}

- (void)resetSession {
    [_main.proto removeMessageService:_updateService];
    [_main.proto stop];
    for (KXSession *worker in [_workers allValues]) {
        [worker.proto stop];
    }
    [_workers removeAllObjects];
    [_keychain removeAll];
    _keychain = [[KXKeychain alloc] initWithPath:_keychainPath];
    [self makeContext];
    [self makeMainSession];
}

- (id)encryptionProvider {
    return _context.encryptionProvider;
}

- (id)keychain {
    return _keychain;
}

- (void)pause {
    _paused = true;
    [_main.proto pause];
    for (KXSession *worker in [_workers allValues]) {
        [worker.proto pause];
    }
}

- (void)resume {
    _paused = false;
    [_main.proto resume];
    for (KXSession *worker in [_workers allValues]) {
        [worker.proto resume];
    }
}

- (int32_t)serverTime {
    if (_context != nil) {
        return (int32_t)[_context globalTime];
    }
    return (int32_t)[[NSDate date] timeIntervalSince1970];
}

@end
