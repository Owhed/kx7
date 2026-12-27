// Host test of the cloud password check: reads the server's parameters (hex, one per line: salt1 salt2 g p B password)
// from the file in argv[1], prints A and M1 in hex. tools/srp_check.py plays the server and checks M1.
#import <Foundation/Foundation.h>
#import "KXTL.h"
#import "KXSRP.h"
#import "KXTomEncryptionProvider.h"

static NSData *KXHexData(NSString *hex) {
    NSMutableData *data = [[NSMutableData alloc] init];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        unsigned int byte = 0;
        sscanf([[hex substringWithRange:NSMakeRange(i, 2)] UTF8String], "%2x", &byte);
        uint8_t b = (uint8_t)byte;
        [data appendBytes:&b length:1];
    }
    return data;
}

static NSString *KXDataHex(NSData *data) {
    NSMutableString *hex = [[NSMutableString alloc] init];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) {
        [hex appendFormat:@"%02x", bytes[i]];
    }
    return hex;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc < 2) {
            return 2;
        }
        NSString *input = [NSString stringWithContentsOfFile:[NSString stringWithUTF8String:argv[1]] encoding:NSUTF8StringEncoding error:nil];
        NSArray *lines = [input componentsSeparatedByString:@"\n"];
        KXTLObject *algo = [KXTLObject objectWithPredicate:@"passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow" fields:@{
            @"salt1": KXHexData(lines[0]), @"salt2": KXHexData(lines[1]), @"g": @([lines[2] intValue]), @"p": KXHexData(lines[3])}];
        KXTLObject *password = [KXTLObject objectWithPredicate:@"account.password" fields:@{
            @"has_password": @YES, @"current_algo": algo, @"srp_B": KXHexData(lines[4]), @"srp_id": @12345,
            @"new_algo": [KXTLObject objectWithPredicate:@"passwordKdfAlgoUnknown"],
            @"new_secure_algo": [KXTLObject objectWithPredicate:@"securePasswordKdfAlgoUnknown"],
            @"secure_random": [NSData data]}];
        NSString *text = [[NSString alloc] initWithData:KXHexData(lines[5]) encoding:NSUTF8StringEncoding];
        KXTLObject *check = KXSRPCheckPassword(password, text, [[KXTomEncryptionProvider alloc] init], nil);
        if (check == nil) {
            printf("nil\n");
            return 1;
        }
        printf("%s\n%s\n", [KXDataHex(check[@"A"]) UTF8String], [KXDataHex(check[@"M1"]) UTF8String]);
    }
    return 0;
}
