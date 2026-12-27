// Host (Linux/GNUstep) stand-ins for the Darwin bits MtProtoKit uses: only for the end-to-end test.
#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <pthread.h>
#include <time.h>
#include <sys/time.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <endian.h>
#ifndef TARGET_OS_IPHONE
#define TARGET_OS_IPHONE 0
#endif
#define TARGET_OS_OSX 0
#define TARGET_OS_MAC 0
#define TARGET_IPHONE_SIMULATOR 0
typedef double CFAbsoluteTime;
typedef double CFTimeInterval;
typedef long CFIndex;
typedef unsigned long CFOptionFlags;
typedef const void *CFTypeRef;
typedef const struct __CFDictionary *CFDictionaryRef;
typedef const struct __CFArray *CFArrayRef;
typedef const struct __CFString *CFStringRef;
typedef int32_t OSStatus;
static inline CFAbsoluteTime CFAbsoluteTimeGetCurrent(void) {
    struct timeval tv; gettimeofday(&tv, 0);
    return (double)tv.tv_sec + tv.tv_usec / 1e6 - 978307200.0;
}
static inline void CFRelease(CFTypeRef r) { (void)r; }
#ifdef __OBJC__
#define CFBridgingRetain(x) ((__bridge_retained CFTypeRef)(x))
#define CFBridgingRelease(x) ((__bridge_transfer id)(x))
#endif
#define CF_RELEASES_ARGUMENT
#define CF_RETURNS_RETAINED
#define CF_RETURNS_NOT_RETAINED
#define CF_ENUM(t, n) enum n : t n; enum n : t
#define CF_OPTIONS(t, n) enum n : t n; enum n : t
#define OSSwapInt16 __builtin_bswap16
#define OSSwapInt32 __builtin_bswap32
#define OSSwapInt64 __builtin_bswap64
#define OSSwapBigToHostInt16 be16toh
#define OSSwapBigToHostInt32 be32toh
#define OSSwapBigToHostInt64 be64toh
#define OSSwapHostToBigInt16 htobe16
#define OSSwapHostToBigInt32 htobe32
#define OSSwapHostToBigInt64 htobe64
#define OSSwapHostToLittleInt32 htole32
#define OSSwapLittleToHostInt32 le32toh
#define OSSwapHostToLittleInt64 htole64
#define OSSwapLittleToHostInt64 le64toh
#define OSSwapHostToLittleInt16 htole16
#define OSSwapLittleToHostInt16 le16toh
// spin locks / atomics
typedef volatile int OSSpinLock;
#define OS_SPINLOCK_INIT 0
static inline void OSSpinLockLock(OSSpinLock *l) { while (__sync_lock_test_and_set(l, 1)) {} }
static inline void OSSpinLockUnlock(OSSpinLock *l) { __sync_lock_release(l); }
static inline bool OSSpinLockTry(OSSpinLock *l) { return !__sync_lock_test_and_set(l, 1); }
static inline int32_t OSAtomicIncrement32(volatile int32_t *v) { return __sync_add_and_fetch(v, 1); }
static inline int32_t OSAtomicIncrement32Barrier(volatile int32_t *v) { return __sync_add_and_fetch(v, 1); }
static inline int32_t OSAtomicDecrement32(volatile int32_t *v) { return __sync_sub_and_fetch(v, 1); }
static inline int32_t OSAtomicAdd32(int32_t a, volatile int32_t *v) { return __sync_add_and_fetch(v, a); }
static inline bool OSAtomicCompareAndSwapInt(int o, int n, volatile int *v) { return __sync_bool_compare_and_swap(v, o, n); }
static inline bool OSAtomicCompareAndSwapPtr(void *o, void *n, void *volatile *v) { return __sync_bool_compare_and_swap(v, o, n); }
static inline bool OSAtomicCompareAndSwapPtrBarrier(void *o, void *n, void *volatile *v) { return __sync_bool_compare_and_swap(v, o, n); }
static inline bool OSAtomicCompareAndSwap32Barrier(int32_t o, int32_t n, volatile int32_t *v) { return __sync_bool_compare_and_swap(v, o, n); }
#define pthread_main_np() 0
#define errSecSuccess 0
typedef const void *SSLConnectionRef;
#define sin_len sin_zero[0]
#define sin6_len sin6_flowinfo
static inline int sysctlbyname(const char *n, void *o, size_t *l, void *nn, size_t nl) { (void)n; (void)o; (void)nn; (void)nl; if (l) *l = 0; return -1; }
static inline int sysctl(int *n, unsigned c, void *o, size_t *l, void *nn, size_t nl) { (void)n; (void)c; (void)o; (void)nn; (void)nl; if (l) *l = 0; return -1; }
#define SO_NOSIGPIPE SO_KEEPALIVE
#define kCFAllocatorDefault NULL
#define kCFAbsoluteTimeIntervalSince1970 978307200.0
#define NSLocalizedStringWithDefaultValue(k, t, b, v, c) (v)
