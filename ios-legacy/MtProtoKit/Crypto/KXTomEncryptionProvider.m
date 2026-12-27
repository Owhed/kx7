#import "KXTomEncryptionProvider.h"

#import <CommonCrypto/CommonDigest.h>
#import <Security/SecRandom.h>
#include "tommath.h"

NS_ASSUME_NONNULL_BEGIN

@interface KXBignum : NSObject <MTBignum, NSCopying> {
    @public
    mp_int _value;
}
@end

@implementation KXBignum

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        if (mp_init(&_value) != MP_OKAY) {
            return nil;
        }
    }
    return self;
}

- (void)dealloc {
    mp_clear(&_value);
}

- (instancetype)copyWithZone:(NSZone * _Nullable)__unused zone {
    KXBignum *result = [[KXBignum alloc] init];
    if (mp_copy(&_value, &result->_value) != MP_OKAY) {
        return nil;
    }
    return result;
}

@end

@interface KXRsaPublicKey : NSObject <MTRsaPublicKey>

@property (nonatomic, strong, readonly) KXBignum *n;
@property (nonatomic, strong, readonly) KXBignum *e;

- (instancetype)initWithN:(KXBignum *)n e:(KXBignum *)e;

@end

@implementation KXRsaPublicKey

- (instancetype)initWithN:(KXBignum *)n e:(KXBignum *)e {
    self = [super init];
    if (self != nil) {
        _n = n;
        _e = e;
    }
    return self;
}

@end

static inline mp_int *KXValue(id<MTBignum> bignum) {
    assert([(id)bignum isKindOfClass:[KXBignum class]]);
    return &((KXBignum *)bignum)->_value;
}

@interface KXBignumContext : NSObject <MTBignumContext>
@end

@implementation KXBignumContext

- (id<MTBignum>)create {
    return [[KXBignum alloc] init];
}

- (id<MTBignum>)clone:(id<MTBignum>)other {
    return [(KXBignum *)other copy];
}

- (void)setConstantTime:(id<MTBignum>)__unused other {
    // libtommath has no constant-time mode; the operations are the same, only timing differs
}

- (void)assignWordTo:(id<MTBignum>)bignum value:(unsigned long)value {
    mp_set_ul(KXValue(bignum), value);
}

- (void)assignHexTo:(id<MTBignum>)bignum value:(NSString *)value {
    if (mp_read_radix(KXValue(bignum), [value UTF8String], 16) != MP_OKAY) {
        mp_zero(KXValue(bignum));
    }
}

- (void)assignBinTo:(id<MTBignum>)bignum value:(NSData *)value {
    if (mp_from_ubin(KXValue(bignum), value.bytes, value.length) != MP_OKAY) {
        mp_zero(KXValue(bignum));
    }
}

- (void)assignOneTo:(id<MTBignum>)bignum {
    mp_set(KXValue(bignum), 1);
}

- (void)assignZeroTo:(id<MTBignum>)bignum {
    mp_zero(KXValue(bignum));
}

- (bool)isOne:(id<MTBignum>)bignum {
    return mp_isone(KXValue(bignum));
}

- (bool)isZero:(id<MTBignum>)bignum {
    return mp_iszero(KXValue(bignum));
}

- (NSData *)getBin:(id<MTBignum>)bignum {
    size_t size = mp_ubin_size(KXValue(bignum));
    NSMutableData *data = [[NSMutableData alloc] initWithLength:size];
    size_t written = 0;
    if (size != 0 && mp_to_ubin(KXValue(bignum), data.mutableBytes, size, &written) != MP_OKAY) {
        return [NSData data];
    }
    [data setLength:written];
    return data;
}

- (int)isPrime:(id<MTBignum>)bignum numberOfChecks:(int)numberOfChecks {
    bool result = false;
    if (mp_prime_is_prime(KXValue(bignum), numberOfChecks, &result) != MP_OKAY) {
        return -1;
    }
    return result ? 1 : 0;
}

- (int)compare:(id<MTBignum>)a with:(id<MTBignum>)b {
    mp_ord order = mp_cmp(KXValue(a), KXValue(b));
    return order == MP_LT ? -1 : (order == MP_GT ? 1 : 0);
}

- (bool)modAddInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b mod:(id<MTBignum>)mod {
    return mp_addmod(KXValue(a), KXValue(b), KXValue(mod), KXValue(result)) == MP_OKAY;
}

- (bool)modSubInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b mod:(id<MTBignum>)mod {
    return mp_submod(KXValue(a), KXValue(b), KXValue(mod), KXValue(result)) == MP_OKAY;
}

- (bool)modMulInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b mod:(id<MTBignum>)mod {
    return mp_mulmod(KXValue(a), KXValue(b), KXValue(mod), KXValue(result)) == MP_OKAY;
}

- (bool)modExpInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b mod:(id<MTBignum>)mod {
    return mp_exptmod(KXValue(a), KXValue(b), KXValue(mod), KXValue(result)) == MP_OKAY;
}

- (bool)addInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b {
    return mp_add(KXValue(a), KXValue(b), KXValue(result)) == MP_OKAY;
}

- (bool)subInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b {
    return mp_sub(KXValue(a), KXValue(b), KXValue(result)) == MP_OKAY;
}

- (bool)mulInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b {
    return mp_mul(KXValue(a), KXValue(b), KXValue(result)) == MP_OKAY;
}

- (bool)expInto:(id<MTBignum>)result a:(id<MTBignum>)a b:(id<MTBignum>)b {
    // only small exponents are used (2^(2048-64))
    if (mp_count_bits(KXValue(b)) > 31) {
        return false;
    }
    return mp_expt_n(KXValue(a), (int)mp_get_l(KXValue(b)), KXValue(result)) == MP_OKAY;
}

- (bool)modInverseInto:(id<MTBignum>)result a:(id<MTBignum>)a mod:(id<MTBignum>)mod {
    return mp_invmod(KXValue(a), KXValue(mod), KXValue(result)) == MP_OKAY;
}

- (unsigned long)modWord:(id<MTBignum>)a mod:(unsigned long)mod {
    mp_int modValue, remainder;
    if (mp_init_multi(&modValue, &remainder, NULL) != MP_OKAY) {
        return 0;
    }
    mp_set_ul(&modValue, mod);
    unsigned long result = 0;
    if (mp_mod(KXValue(a), &modValue, &remainder) == MP_OKAY) {
        result = mp_get_ul(&remainder);
    }
    mp_clear_multi(&modValue, &remainder, NULL);
    return result;
}

- (bool)rightShift1Bit:(id<MTBignum>)result a:(id<MTBignum>)a {
    return mp_div_2(KXValue(a), KXValue(result)) == MP_OKAY;
}

- (id<MTBignum>)rsaGetE:(id<MTRsaPublicKey>)publicKey {
    return [((KXRsaPublicKey *)publicKey).e copy];
}

- (id<MTBignum>)rsaGetN:(id<MTRsaPublicKey>)publicKey {
    return [((KXRsaPublicKey *)publicKey).n copy];
}

@end

// --- minimal DER reader for RSA public keys

static bool KXDerReadHeader(const uint8_t *bytes, size_t length, size_t *offset, uint8_t expectedTag, size_t *contentLength) {
    if (*offset + 2 > length || bytes[*offset] != expectedTag) {
        return false;
    }
    (*offset)++;
    size_t size = bytes[(*offset)++];
    if (size & 0x80) {
        size_t count = size & 0x7f;
        if (count == 0 || count > 4 || *offset + count > length) {
            return false;
        }
        size = 0;
        for (size_t i = 0; i < count; i++) {
            size = (size << 8) | bytes[(*offset)++];
        }
    }
    if (*offset + size > length) {
        return false;
    }
    *contentLength = size;
    return true;
}

static KXBignum * _Nullable KXDerReadInteger(const uint8_t *bytes, size_t length, size_t *offset) {
    size_t size = 0;
    if (!KXDerReadHeader(bytes, length, offset, 0x02, &size)) {
        return nil;
    }
    KXBignum *result = [[KXBignum alloc] init];
    if (mp_from_ubin(&result->_value, bytes + *offset, size) != MP_OKAY) {
        return nil;
    }
    *offset += size;
    return result;
}

static KXRsaPublicKey * _Nullable KXParsePkcs1(const uint8_t *bytes, size_t length) {
    size_t offset = 0, size = 0;
    if (!KXDerReadHeader(bytes, length, &offset, 0x30, &size)) {
        return nil;
    }
    KXBignum *n = KXDerReadInteger(bytes, length, &offset);
    KXBignum *e = n != nil ? KXDerReadInteger(bytes, length, &offset) : nil;
    if (n == nil || e == nil) {
        return nil;
    }
    return [[KXRsaPublicKey alloc] initWithN:n e:e];
}

static KXRsaPublicKey * _Nullable KXParseSpki(const uint8_t *bytes, size_t length) {
    size_t offset = 0, size = 0;
    if (!KXDerReadHeader(bytes, length, &offset, 0x30, &size)) {
        return nil;
    }
    size_t algorithmLength = 0;
    if (!KXDerReadHeader(bytes, length, &offset, 0x30, &algorithmLength)) {
        return nil;
    }
    offset += algorithmLength;
    size_t bitStringLength = 0;
    if (!KXDerReadHeader(bytes, length, &offset, 0x03, &bitStringLength) || bitStringLength < 1) {
        return nil;
    }
    offset += 1; // unused bits
    return KXParsePkcs1(bytes + offset, bitStringLength - 1);
}

static NSData * _Nullable KXPemBody(NSString *pem, bool *isSpki) {
    *isSpki = [pem rangeOfString:@"BEGIN PUBLIC KEY"].location != NSNotFound;
    NSMutableString *base64 = [[NSMutableString alloc] init];
    for (NSString *line in [pem componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (trimmed.length == 0 || [trimmed hasPrefix:@"-----"]) {
            continue;
        }
        [base64 appendString:trimmed];
    }
    if (base64.length == 0) {
        return nil;
    }
    return [[NSData alloc] initWithBase64Encoding:base64];
}

static NSData *KXSha1(NSData *data) {
    uint8_t digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static NSData *KXMgf1Sha1(NSData *seed, NSUInteger length) {
    NSMutableData *result = [[NSMutableData alloc] init];
    for (uint32_t counter = 0; result.length < length; counter++) {
        NSMutableData *block = [seed mutableCopy];
        uint8_t c[4] = { (uint8_t)(counter >> 24), (uint8_t)(counter >> 16), (uint8_t)(counter >> 8), (uint8_t)counter };
        [block appendBytes:c length:4];
        [result appendData:KXSha1(block)];
    }
    [result setLength:length];
    return result;
}

@implementation KXTomEncryptionProvider

- (id<MTBignumContext>)createBignumContext {
    return [[KXBignumContext alloc] init];
}

- (NSData * _Nullable)rawEncrypt:(KXRsaPublicKey *)key data:(NSData *)data padTo:(NSUInteger)padTo {
    KXBignumContext *context = [[KXBignumContext alloc] init];
    KXBignum *a = (KXBignum *)[context create];
    [context assignBinTo:a value:data];
    KXBignum *r = (KXBignum *)[context create];
    if (![context modExpInto:r a:a b:key.e mod:key.n]) {
        return nil;
    }
    NSData *result = [context getBin:r];
    if (padTo > result.length) {
        NSMutableData *padded = [[NSMutableData alloc] initWithLength:padTo - result.length];
        [padded appendData:result];
        result = padded;
    }
    return result;
}

- (NSData * _Nullable)rsaEncryptWithPublicKey:(NSString *)publicKey data:(NSData *)data {
    KXRsaPublicKey *key = (KXRsaPublicKey *)[self parseRSAPublicKey:publicKey];
    if (key == nil) {
        return nil;
    }
    return [self rawEncrypt:key data:data padTo:0];
}

// RSAES-OAEP with SHA-1 and MGF1-SHA-1, an empty label: what OpenSSL's RSA_PKCS1_OAEP_PADDING does
- (NSData * _Nullable)rsaEncryptPKCS1OAEPWithPublicKey:(NSString *)publicKey data:(NSData *)data {
    KXRsaPublicKey *key = (KXRsaPublicKey *)[self parseRSAPublicKey:publicKey];
    if (key == nil) {
        return nil;
    }
    NSUInteger k = (NSUInteger)mp_ubin_size(&key.n->_value);
    NSUInteger hashLength = CC_SHA1_DIGEST_LENGTH;
    if (k < 2 * hashLength + 2 || data.length > k - 2 * hashLength - 2) {
        return nil;
    }
    NSMutableData *dataBlock = [KXSha1([NSData data]) mutableCopy];
    [dataBlock increaseLengthBy:k - data.length - 2 * hashLength - 2];
    uint8_t one = 1;
    [dataBlock appendBytes:&one length:1];
    [dataBlock appendData:data];

    NSMutableData *seed = [[NSMutableData alloc] initWithLength:hashLength];
    if (SecRandomCopyBytes(kSecRandomDefault, hashLength, seed.mutableBytes) != 0) {
        return nil;
    }
    NSData *dataMask = KXMgf1Sha1(seed, dataBlock.length);
    uint8_t *db = dataBlock.mutableBytes;
    const uint8_t *dm = dataMask.bytes;
    for (NSUInteger i = 0; i < dataBlock.length; i++) {
        db[i] ^= dm[i];
    }
    NSData *seedMask = KXMgf1Sha1(dataBlock, hashLength);
    uint8_t *s = seed.mutableBytes;
    const uint8_t *sm = seedMask.bytes;
    for (NSUInteger i = 0; i < hashLength; i++) {
        s[i] ^= sm[i];
    }
    NSMutableData *encoded = [[NSMutableData alloc] initWithLength:1];
    [encoded appendData:seed];
    [encoded appendData:dataBlock];
    return [self rawEncrypt:key data:encoded padTo:k];
}

- (id<MTRsaPublicKey>)parseRSAPublicKey:(NSString *)publicKey {
    bool isSpki = false;
    NSData *der = KXPemBody(publicKey, &isSpki);
    if (der == nil) {
        return (id<MTRsaPublicKey>)nil;
    }
    KXRsaPublicKey *key = isSpki ? KXParseSpki(der.bytes, der.length) : KXParsePkcs1(der.bytes, der.length);
    if (key == nil && !isSpki) {
        key = KXParseSpki(der.bytes, der.length);
    }
    return key;
}

- (NSData *)macosRSAEncrypt:(NSString *)publicKey data:(NSData *)data {
    return [self rsaEncryptWithPublicKey:publicKey data:data] ?: [NSData data];
}

@end

NS_ASSUME_NONNULL_END
