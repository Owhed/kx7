#import "KXSRP.h"

#import <Security/SecRandom.h>
#import <MtProtoKit/MTEncryption.h>
#import <MtProtoKit/MTKeychain.h>
#import <EncryptionProvider/EncryptionProvider.h>
#import "KXTL.h"

static NSData *KXPadded(NSData *data, NSUInteger length) {
    if (data.length >= length) {
        return data;
    }
    NSMutableData *result = [[NSMutableData alloc] initWithLength:length - data.length];
    [result appendData:data];
    return result;
}

static NSData *KXConcat(NSArray *parts) {
    NSMutableData *result = [[NSMutableData alloc] init];
    for (NSData *part in parts) {
        [result appendData:part];
    }
    return result;
}

static NSData *KXXor(NSData *a, NSData *b) {
    NSMutableData *result = [a mutableCopy];
    uint8_t *r = result.mutableBytes;
    const uint8_t *bb = b.bytes;
    for (NSUInteger i = 0; i < MIN(a.length, b.length); i++) {
        r[i] ^= bb[i];
    }
    return result;
}

KXTLObject *KXSRPCheckPassword(KXTLObject *accountPassword, NSString *password, id provider, id keychain) {
    KXTLObject *algo = [accountPassword object:@"current_algo"];
    if (![algo is:@"passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow"]) {
        NSLog(@"[kx7] SRP: unsupported algorithm %@", algo.predicate);
        return nil;
    }
    NSData *salt1 = algo[@"salt1"];
    NSData *salt2 = algo[@"salt2"];
    int32_t gValue = [algo int32:@"g"];
    NSData *p = algo[@"p"];
    NSData *srpB = accountPassword[@"srp_B"];
    NSNumber *srpId = accountPassword[@"srp_id"];
    if (salt1 == nil || salt2 == nil || p == nil || srpB == nil || srpId == nil) {
        return nil;
    }
    if (gValue < 0 || !MTCheckIsSafeG((unsigned int)gValue) || !MTCheckMod(provider, p, (unsigned int)gValue, keychain) || !MTCheckIsSafePrime(provider, p, keychain)) {
        NSLog(@"[kx7] SRP: unsafe group");
        return nil;
    }
    NSData *passwordData = [password dataUsingEncoding:NSUTF8StringEncoding allowLossyConversion:true] ?: [NSData data];

    NSMutableData *a = [[NSMutableData alloc] initWithLength:p.length];
    if (SecRandomCopyBytes(kSecRandomDefault, a.length, a.mutableBytes) != 0) {
        return nil;
    }
    uint8_t gBytes[4] = { (uint8_t)(gValue >> 24), (uint8_t)(gValue >> 16), (uint8_t)(gValue >> 8), (uint8_t)gValue };
    NSData *g = [NSData dataWithBytes:gBytes length:4];

    if (!MTCheckIsSafeB(provider, srpB, p)) {
        return nil;
    }
    NSData *B = KXPadded(srpB, p.length);
    NSData *A = KXPadded(MTExp(provider, g, a, p), p.length);
    NSData *u = MTSha256(KXConcat(@[A, B]));
    if (MTIsZero(provider, u)) {
        return nil;
    }
    NSData *inner = MTSha256(KXConcat(@[salt2, MTSha256(KXConcat(@[salt1, passwordData, salt1])), salt2]));
    NSData *pbkdf = MTPBKDF2(inner, salt1, 100000);
    if (pbkdf == nil) {
        return nil;
    }
    NSData *x = MTSha256(KXConcat(@[salt2, pbkdf, salt2]));
    NSData *gx = MTExp(provider, g, x, p);
    NSData *k = MTSha256(KXConcat(@[p, KXPadded(g, p.length)]));
    NSData *s1 = MTModSub(provider, B, MTModMul(provider, k, gx, p), p);
    if (s1 == nil || !MTCheckIsSafeGAOrB(provider, s1, p)) {
        return nil;
    }
    NSData *s2 = MTAdd(provider, a, MTMul(provider, u, x));
    NSData *S = MTExp(provider, s1, s2, p);
    NSData *K = MTSha256(KXPadded(S, p.length));
    NSData *m1 = KXXor(MTSha256(p), MTSha256(KXPadded(g, p.length)));
    NSData *M = MTSha256(KXConcat(@[m1, MTSha256(salt1), MTSha256(salt2), A, B, K]));
    return [KXTLObject objectWithPredicate:@"inputCheckPasswordSRP" fields:@{@"srp_id": srpId, @"A": A, @"M1": M}];
}
