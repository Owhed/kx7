// Host tests only: SecRandomCopyBytes on OpenSSL.
#ifndef KX_HOST_SECRANDOM_H
#define KX_HOST_SECRANDOM_H
#include <openssl/rand.h>
#include <stddef.h>
#define kSecRandomDefault NULL
static inline int SecRandomCopyBytes(const void *rnd, size_t count, void *bytes) {
    (void)rnd;
    return RAND_bytes((unsigned char *)bytes, (int)count) == 1 ? 0 : -1;
}
#endif
