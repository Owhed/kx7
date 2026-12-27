// Host tests only: CommonCrypto's digests on top of OpenSSL.
#ifndef KX_HOST_COMMONDIGEST_H
#define KX_HOST_COMMONDIGEST_H
#include <openssl/sha.h>
#include <openssl/md5.h>
typedef uint32_t CC_LONG;
#define CC_SHA1_DIGEST_LENGTH SHA_DIGEST_LENGTH
#define CC_SHA256_DIGEST_LENGTH SHA256_DIGEST_LENGTH
#define CC_SHA512_DIGEST_LENGTH SHA512_DIGEST_LENGTH
#define CC_MD5_DIGEST_LENGTH MD5_DIGEST_LENGTH
typedef SHA256_CTX CC_SHA256_CTX;
typedef SHA_CTX CC_SHA1_CTX;
#define CC_SHA1(d, l, o) SHA1((const unsigned char *)(d), (l), (o))
#define CC_SHA256(d, l, o) SHA256((const unsigned char *)(d), (l), (o))
#define CC_SHA512(d, l, o) SHA512((const unsigned char *)(d), (l), (o))
#define CC_MD5(d, l, o) MD5((const unsigned char *)(d), (l), (o))
#define CC_SHA256_Init SHA256_Init
#define CC_SHA256_Update SHA256_Update
#define CC_SHA256_Final SHA256_Final
#define CC_SHA1_Init SHA1_Init
#define CC_SHA1_Update SHA1_Update
#define CC_SHA1_Final SHA1_Final
#endif
