// Host test for what the auth key exchange needs from KXTomEncryptionProvider (libtommath):
// the server key fingerprint, prime checks of Telegram's DH prime, modular exponentiation, raw RSA.
#import <Foundation/Foundation.h>
#import <MtProtoKit/MTEncryption.h>
#import "KXTomEncryptionProvider.h"

// the production key from MTDatacenterAuthMessageService.m
static NSString *const KXServerKey = @"-----BEGIN RSA PUBLIC KEY-----\n"
    "MIIBCgKCAQEA6LszBcC1LGzyr992NzE0ieY+BSaOW622Aa9Bd4ZHLl+TuFQ4lo4g\n"
    "5nKaMBwK/BIb9xUfg0Q29/2mgIR6Zr9krM7HjuIcCzFvDtr+L0GQjae9H0pRB2OO\n"
    "62cECs5HKhT5DZ98K33vmWiLowc621dQuwKWSQKjWf50XYFw42h21P2KXUGyp2y/\n"
    "+aEyZ+uVgLLQbRA1dEjSDZ2iGRy12Mk5gpYc397aYp438fsJoHIgJ2lgMv5h7WY9\n"
    "t6N/byY9Nw9p21Og3AoXSL2q/2IJ1WRUhebgAdGVMlV1fkuOQoEzR7EdpqtQD9Cs\n"
    "5+bfo3Nhmcyvk5ftB0WkJ9z6bNZ7yxrP8wIDAQAB\n"
    "-----END RSA PUBLIC KEY-----";

@interface KXMemoryKeychain : NSObject
@end
@implementation KXMemoryKeychain {
    NSMutableDictionary *_values;
}
- (instancetype)init { self = [super init]; _values = [NSMutableDictionary dictionary]; return self; }
- (void)setObject:(id)object forKey:(NSString *)aKey group:(NSString *)group { _values[[group stringByAppendingString:aKey]] = object; }
- (id)objectForKey:(NSString *)aKey group:(NSString *)group { return _values[[group stringByAppendingString:aKey]]; }
- (void)removeObjectForKey:(NSString *)aKey group:(NSString *)group { [_values removeObjectForKey:[group stringByAppendingString:aKey]]; }
- (void)dropGroup:(NSString *)group { (void)group; }
- (NSDictionary *)dictionaryForKey:(NSString *)aKey group:(NSString *)group { return [self objectForKey:aKey group:group]; }
- (NSNumber *)numberForKey:(NSString *)aKey group:(NSString *)group { return [self objectForKey:aKey group:group]; }
@end

static NSData *KXHex(NSString *hex) {
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger i = 0; i + 1 < hex.length; i += 2) {
        unsigned value = 0;
        sscanf([[hex substringWithRange:NSMakeRange(i, 2)] UTF8String], "%2x", &value);
        uint8_t b = (uint8_t)value;
        [data appendBytes:&b length:1];
    }
    return data;
}

static NSString *KXHexString(NSData *data) {
    NSMutableString *s = [NSMutableString string];
    const uint8_t *b = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) [s appendFormat:@"%02x", b[i]];
    return s;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        int failures = 0;
        KXTomEncryptionProvider *provider = [[KXTomEncryptionProvider alloc] init];
        NSString *key = KXServerKey;
        uint64_t fingerprint = MTRsaFingerprint(provider, key);
        printf("fingerprint %016llx\n", (unsigned long long)fingerprint);
        if (fingerprint != 0xd09d1d85de64fd85ULL) {
            printf("FAIL fingerprint\n");
            failures++;
        }
        // Telegram's DH prime (the one MTCheckIsSafePrime knows) and a byte changed: real checks, no cache
        NSString *primeHex = @"c71caeb9c6b1c9048e6c522f70f13f73980d40238e3e21c14934d037563d930f48198a0aa7c14058229493d22530f4dbfa336f6e0ac925139543aed44cce7c3720fd51f69458705ac68cd4fe6b6b13abdc9746512969328454f18faf8c595f642477fe96bb2a941d5bcd1d4ac8cc49880708fa9b378e3c4f3a9060bee67cf9a4a4a695811051907e162753b56b0f6b410dba74d8a84b2a14b3144e0ef1284754fd17ed950d5965b4b9dd46582db1178d169c6bc465b0d6ff9ca3928fef5b9ae4e418fc15e83ebea0f87fa9ff5eed70050ded2849f47bf959d956850ce929851f0d8115f635b105ee2e4e15d04b2454bf6f4fadf034b10403119cd8e3b92fcc5b";
        NSData *prime = KXHex(primeHex);
        id<MTBignumContext> context = [provider createBignumContext];
        id<MTBignum> p = [context create];
        [context assignBinTo:p value:prime];
        NSDate *start = [NSDate date];
        int isPrime = [context isPrime:p numberOfChecks:64];
        printf("isPrime(dh_prime) = %d in %.2f s\n", isPrime, -[start timeIntervalSinceNow]);
        if (isPrime != 1) {
            printf("FAIL isPrime\n");
            failures++;
        }
        NSMutableData *notPrime = [prime mutableCopy];
        ((uint8_t *)notPrime.mutableBytes)[255] ^= 2;
        id<MTBignum> np = [context create];
        [context assignBinTo:np value:notPrime];
        if ([context isPrime:np numberOfChecks:64] != 0) {
            printf("FAIL isPrime(not prime)\n");
            failures++;
        }
        id<MTKeychain> keychain = (id<MTKeychain>)[[KXMemoryKeychain alloc] init];
        for (unsigned g = 2; g <= 7; g++) {
            bool ok = MTCheckMod(provider, prime, g, keychain);
            printf("checkMod g=%u: %d\n", g, ok);
        }
        if (!MTCheckMod(provider, prime, 3, keychain)) {
            printf("FAIL checkMod 3\n");
            failures++;
        }
        // g^a mod p and the safety range check, printed for the Python cross-check
        NSData *a = KXHex(@"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef");
        NSData *ga = MTExp(provider, KXHex(@"03"), a, prime);
        printf("ga %s\n", [KXHexString(ga) UTF8String]);
        if (!MTCheckIsSafeGAOrB(provider, ga, prime)) {
            printf("FAIL safe ga\n");
            failures++;
        }
        NSData *message = KXHex(@"00112233445566778899aabbccddeeff");
        NSData *rsa = [provider rsaEncryptWithPublicKey:key data:message];
        printf("rsa %s\n", [KXHexString(rsa) UTF8String]);
        printf("Handshake tests: %d failures\n", failures);
        (void)argc; (void)argv;
        return failures == 0 ? 0 : 1;
    }
}
