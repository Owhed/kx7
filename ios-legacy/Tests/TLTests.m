// Host tests of the TL layer (Linux + GNUstep, or macOS): tools/run_host_tests.sh
#import <Foundation/Foundation.h>
#import "KXTL.h"

static int failures = 0;
#define CHECK(cond, ...) do { if (!(cond)) { failures++; NSLog(@"FAIL line %d: %@", __LINE__, [NSString stringWithFormat:@"" __VA_ARGS__]); } } while (0)

static NSString *hex(NSData *data) {
    NSMutableString *s = [NSMutableString string];
    const uint8_t *b = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) [s appendFormat:@"%02x", b[i]];
    return s;
}

int main(void) {
    @autoreleasepool {
        // help.getConfig#c4f9186b = Config
        KXTLResponseParser parser = nil;
        NSData *getConfig = [KXTL function:@"help.getConfig" args:nil parser:&parser];
        CHECK([hex(getConfig) isEqualToString:@"6b18f9c4"], @"help.getConfig %@", hex(getConfig));
        CHECK(parser != nil);

        // inputPeerUser#dde8a54c user_id:long access_hash:long, 64-bit ids
        KXTLObject *peer = [KXTLObject objectWithPredicate:@"inputPeerUser" fields:@{@"user_id": @(5000000000LL), @"access_hash": @(-1LL)}];
        NSData *peerData = [peer serialize];
        CHECK([hex(peerData) isEqualToString:@"4ca5e8dd00f2052a01000000ffffffffffffffff"], @"inputPeerUser %@", hex(peerData));
        KXTLObject *peerBack = [KXTLObject parse:peerData];
        CHECK([peerBack is:@"inputPeerUser"] && [peerBack int64:@"user_id"] == 5000000000LL && [peerBack int64:@"access_hash"] == -1, @"%@", peerBack);
        CHECK([[peerBack type] isEqualToString:@"InputPeer"], @"type %@", [peerBack type]);

        // flags: messages.sendMessage with no_webpage (flags.1) and a string that needs padding
        NSData *send = [KXTL function:@"messages.sendMessage" args:@{
            @"no_webpage": @YES,
            @"peer": [KXTLObject objectWithPredicate:@"inputPeerSelf"],
            @"message": @"hi",
            @"random_id": @(1)
        } parser:&parser];
        CHECK(send != nil);
        // id, flags (bit 1 = no_webpage), peer, message "hi" (02 68 69 00), random_id
        NSString *sendHex = hex(send);
        CHECK([sendHex rangeOfString:@"02000000"].location == 8, @"flags at %@", sendHex);
        CHECK([sendHex rangeOfString:@"c97ea07d" "02686900" "0100000000000000"].location != NSNotFound, @"sendMessage %@", sendHex);

        // a long string (>253 bytes) round trip through a constructor with flags and optional fields
        NSString *longText = [@"" stringByPaddingToLength:300 withString:@"я" startingAtIndex:0];
        KXTLObject *user = [KXTLObject objectWithPredicate:@"user" fields:@{
            @"id": @(123456789012LL), @"first_name": longText, @"bot": @YES, @"bot_info_version": @(3), @"access_hash": @(42)
        }];
        NSData *userData = [user serialize];
        CHECK(userData != nil);
        KXTLObject *userBack = [KXTLObject parse:userData];
        CHECK([[userBack string:@"first_name"] isEqualToString:longText], @"long string");
        CHECK([userBack flag:@"bot"] && ![userBack flag:@"min"], @"flags %@", userBack.fields[@"flags"]);
        CHECK(userBack[@"last_name"] == nil, @"absent optional");
        CHECK([userBack int32:@"bot_info_version"] == 3, @"shared flag bit");
        // a flag set by one field while the other field of the same bit is missing is refused
        KXTLObject *halfBot = [KXTLObject objectWithPredicate:@"user" fields:@{@"id": @1, @"bot": @YES}];
        CHECK([halfBot serialize] == nil, @"shared bit without value");
        CHECK([userBack int64:@"id"] == 123456789012LL);

        // vector result parse: Vector<long>
        NSMutableData *vec = [NSMutableData data];
        uint32_t v[] = { 0x1cb5c415, 2 }; [vec appendBytes:v length:8];
        int64_t a = 7, b = -9; [vec appendBytes:&a length:8]; [vec appendBytes:&b length:8];
        KXTLResponseParser p2 = nil;
        NSData *req = [KXTL function:@"messages.getMessagesViews" args:@{@"peer": [KXTLObject objectWithPredicate:@"inputPeerSelf"], @"id": @[@1, @2], @"increment": @NO} parser:&p2];
        CHECK(req != nil);
        // a function that returns Vector<long>: contacts.getContactIDs#7adc669d hash:long = Vector<int>
        KXTLResponseParser p3 = nil;
        [KXTL function:@"contacts.getContactIDs" args:@{@"hash": @0} parser:&p3];
        NSMutableData *ints = [NSMutableData data];
        uint32_t iv[] = { 0x1cb5c415, 3, 1, 2, 3 }; [ints appendBytes:iv length:sizeof(iv)];
        NSArray *idsBack = p3(ints);
        CHECK([idsBack isEqual:(@[@1, @2, @3])], @"Vector<int> %@", idsBack);
        (void)vec;

        // missing required field fails
        CHECK([KXTL function:@"messages.sendMessage" args:@{@"message": @"x"} parser:NULL] == nil);

        // initConnection wrapping generic !X
        NSData *inner = [KXTL function:@"help.getConfig" args:nil parser:NULL];
        NSData *wrapped = [KXTL function:@"invokeWithLayer" args:@{@"layer": @(KX_TL_LAYER), @"query": inner} parser:NULL];
        CHECK([hex(wrapped) isEqualToString:[@"0d0d9bdaec000000" stringByAppendingString:hex(inner)]], @"invokeWithLayer %@", hex(wrapped));
    }
    NSLog(@"TL tests: %d failures", failures);
    return failures == 0 ? 0 : 1;
}
