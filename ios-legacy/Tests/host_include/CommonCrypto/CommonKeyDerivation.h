// Host tests only: PBKDF2 on OpenSSL.
#ifndef KX_HOST_COMMONKEYDERIVATION_H
#define KX_HOST_COMMONKEYDERIVATION_H
#include <openssl/evp.h>
enum { kCCPBKDF2 = 2 };
enum { kCCPRFHmacAlgSHA1 = 1, kCCPRFHmacAlgSHA256 = 3, kCCPRFHmacAlgSHA512 = 5 };
static inline int CCKeyDerivationPBKDF(uint32_t algorithm, const char *password, size_t passwordLen, const uint8_t *salt, size_t saltLen, uint32_t prf, unsigned rounds, uint8_t *derivedKey, size_t derivedKeyLen) {
    (void)algorithm;
    const EVP_MD *md = prf == kCCPRFHmacAlgSHA512 ? EVP_sha512() : (prf == kCCPRFHmacAlgSHA256 ? EVP_sha256() : EVP_sha1());
    return PKCS5_PBKDF2_HMAC(password, (int)passwordLen, salt, (int)saltLen, (int)rounds, md, (int)derivedKeyLen, derivedKey) == 1 ? 0 : -1;
}
#endif
