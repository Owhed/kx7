#include <openssl/hmac.h>
#include <openssl/evp.h>
enum { kCCHmacAlgSHA1 = 0, kCCHmacAlgMD5 = 1, kCCHmacAlgSHA256 = 2 };
static inline void CCHmac(int alg, const void *key, size_t keyLength, const void *data, size_t dataLength, void *out) {
    unsigned int len = 0;
    HMAC(alg == kCCHmacAlgSHA256 ? EVP_sha256() : EVP_sha1(), key, (int)keyLength, data, dataLength, out, &len);
}
