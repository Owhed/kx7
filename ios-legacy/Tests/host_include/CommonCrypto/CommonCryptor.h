// Host tests only: the part of CommonCryptor that MtProtoKit uses (AES-128/256 ECB and CBC), on OpenSSL.
#ifndef KX_HOST_COMMONCRYPTOR_H
#define KX_HOST_COMMONCRYPTOR_H
#include <openssl/evp.h>
#include <stddef.h>
#include <stdint.h>
typedef int32_t CCCryptorStatus;
typedef int32_t CCStatus;
typedef uint32_t CCOperation, CCAlgorithm, CCOptions;
enum { kCCSuccess = 0, kCCParamError = -4300 };
enum { kCCEncrypt = 0, kCCDecrypt = 1 };
enum { kCCAlgorithmAES128 = 0, kCCAlgorithmAES = 0 };
enum { kCCOptionPKCS7Padding = 1, kCCOptionECBMode = 2 };
enum { kCCBlockSizeAES128 = 16 };
typedef EVP_CIPHER_CTX *CCCryptorRef;
static inline const EVP_CIPHER *KXHostCipher(size_t keyLength, CCOptions options) {
    bool ecb = (options & kCCOptionECBMode) != 0;
    if (keyLength == 32) return ecb ? EVP_aes_256_ecb() : EVP_aes_256_cbc();
    if (keyLength == 24) return ecb ? EVP_aes_192_ecb() : EVP_aes_192_cbc();
    return ecb ? EVP_aes_128_ecb() : EVP_aes_128_cbc();
}
static inline CCCryptorStatus CCCryptorCreate(CCOperation op, CCAlgorithm alg, CCOptions options, const void *key, size_t keyLength, const void *iv, CCCryptorRef *ref) {
    (void)alg;
    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    EVP_CipherInit_ex(ctx, KXHostCipher(keyLength, options), NULL, (const unsigned char *)key, (const unsigned char *)iv, op == kCCEncrypt);
    EVP_CIPHER_CTX_set_padding(ctx, (options & kCCOptionPKCS7Padding) != 0);
    *ref = ctx;
    return kCCSuccess;
}
static inline CCCryptorStatus CCCryptorUpdate(CCCryptorRef ref, const void *in, size_t inLength, void *out, size_t outAvailable, size_t *outMoved) {
    (void)outAvailable;
    int moved = 0;
    EVP_CipherUpdate(ref, (unsigned char *)out, &moved, (const unsigned char *)in, (int)inLength);
    if (outMoved) *outMoved = (size_t)moved;
    return kCCSuccess;
}
static inline CCCryptorStatus CCCryptorRelease(CCCryptorRef ref) {
    EVP_CIPHER_CTX_free(ref);
    return kCCSuccess;
}
static inline CCCryptorStatus CCCrypt(CCOperation op, CCAlgorithm alg, CCOptions options, const void *key, size_t keyLength, const void *iv, const void *in, size_t inLength, void *out, size_t outAvailable, size_t *outMoved) {
    CCCryptorRef ref;
    CCCryptorCreate(op, alg, options, key, keyLength, iv, &ref);
    size_t moved = 0;
    CCCryptorUpdate(ref, in, inLength, out, outAvailable, &moved);
    int last = 0;
    EVP_CipherFinal_ex(ref, (unsigned char *)out + moved, &last);
    CCCryptorRelease(ref);
    if (outMoved) *outMoved = moved + (size_t)last;
    return kCCSuccess;
}
#endif
