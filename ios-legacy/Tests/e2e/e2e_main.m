// End-to-end: KXNetwork + MtProtoKit against tools/fake_mtproto.py on localhost
#import <Foundation/Foundation.h>
#import <signal.h>
#import "KXNetwork.h"
#import "KXTL.h"
#import <MtProtoKit/MTRpcError.h>
#import <MtProtoKit/MTLogging.h>

static void KXLog(NSString *s) {
    fprintf(stderr, "[mt] %s\n", s.UTF8String);
}

int main(void) {
    @autoreleasepool {
        signal(SIGPIPE, SIG_IGN);
        if (getenv("KX_MTLOG")) { MTLogSetEnabled(true); MTLogSetLoggingFunction(KXLog); MTLogSetShortLoggingFunction(KXLog); }
        KXNetwork *network = [KXNetwork shared];
        NSDictionary *args = @{@"phone_number": @"34664842236", @"api_id": @1, @"api_hash": @"x", @"settings": [KXTLObject objectWithPredicate:@"codeSettings"]};
        NSDate *start = [NSDate date];
        [network call:@"auth.sendCode" args:args completion:^(KXTLObject *result, MTRpcError *error) {
            printf("completion after %.1f s: result %s error %s\n", -[start timeIntervalSinceNow], result ? "yes" : "no", error.errorDescription.UTF8String ?: "-");
            exit(0);
        }];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            printf("HANG: no answer in 40 s\n");
            exit(1);
        });
        dispatch_main();
    }
}
