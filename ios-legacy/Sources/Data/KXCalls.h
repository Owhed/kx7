#import <Foundation/Foundation.h>

@class KXTLObject;

// Incoming voice calls. Current Telegram apps only talk the WebRTC call protocol (tgcalls InstanceV2), which
// cannot be built for iOS 6 / armv7 with C++11, so kx7 for iOS 6 shows the ringing call and can decline it;
// answering happens on another device.
extern NSString *const KXIncomingCallNotification;   // userInfo: @"call" (phoneCallRequested), @"peer"
extern NSString *const KXCallEndedNotification;      // userInfo: @"id"

@interface KXCalls : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) KXTLObject *ringingCall;

- (void)applyUpdate:(KXTLObject *)update;
- (void)declineRingingCall;

@end
