#import "KXCalls.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXPeers.h"
#import "KXStore.h"
#import "KXAccount.h"

NSString *const KXIncomingCallNotification = @"KXIncomingCallNotification";
NSString *const KXCallEndedNotification = @"KXCallEndedNotification";

@implementation KXCalls

+ (instancetype)shared {
    static KXCalls *calls = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        calls = [[KXCalls alloc] init];
    });
    return calls;
}

- (KXTLObject *)inputCall:(KXTLObject *)call {
    return [KXTLObject objectWithPredicate:@"inputPhoneCall" fields:@{@"id": call[@"id"] ?: @0, @"access_hash": call[@"access_hash"] ?: @0}];
}

- (void)applyUpdate:(KXTLObject *)update {
    KXTLObject *call = [update object:@"phone_call"];
    if (call == nil) {
        return;
    }
    int64_t callId = [call int64:@"id"];
    if ([call is:@"phoneCallRequested"]) {
        if ([call int64:@"participant_id"] != [KXAccount shared].userId) {
            return;
        }
        if (_ringingCall != nil && [_ringingCall int64:@"id"] != callId) {
            // already ringing: the second caller hears "busy"
            [self discard:call reason:@"phoneCallDiscardReasonBusy"];
            return;
        }
        _ringingCall = call;
        [[KXNetwork shared] call:@"phone.receivedCall" args:@{@"peer": [self inputCall:call]} completion:nil];
        NSString *peer = KXPeerKeyForUser([call int64:@"admin_id"]);
        [[NSNotificationCenter defaultCenter] postNotificationName:KXIncomingCallNotification object:self userInfo:@{@"call": call, @"peer": peer}];
    } else if (_ringingCall != nil && [_ringingCall int64:@"id"] == callId && ![call is:@"phoneCallWaiting"]) {
        // answered on another device, or the caller hung up
        _ringingCall = nil;
        [[NSNotificationCenter defaultCenter] postNotificationName:KXCallEndedNotification object:self userInfo:@{@"id": @(callId)}];
    }
}

- (void)discard:(KXTLObject *)call reason:(NSString *)reason {
    NSDictionary *args = @{@"peer": [self inputCall:call], @"duration": @0, @"reason": [KXTLObject objectWithPredicate:reason], @"connection_id": @0};
    [[KXNetwork shared] call:@"phone.discardCall" args:args completion:^(KXTLObject *updates, __unused MTRpcError *error) {
        if (updates != nil) {
            [KXNetwork shared].updatesHandler(updates);
        }
    }];
}

- (void)declineRingingCall {
    KXTLObject *call = _ringingCall;
    if (call == nil) {
        return;
    }
    _ringingCall = nil;
    [self discard:call reason:@"phoneCallDiscardReasonHangup"];
    [[NSNotificationCenter defaultCenter] postNotificationName:KXCallEndedNotification object:self userInfo:@{@"id": call[@"id"] ?: @0}];
}

@end
