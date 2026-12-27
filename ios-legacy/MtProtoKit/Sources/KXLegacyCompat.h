// kx7 iOS 6: replacements for the few iOS 7+ APIs MtProtoKit uses. Included first in every MtProtoKit file
// (-include in the Makefile).
#ifndef KXLegacyCompat_h
#define KXLegacyCompat_h

#ifdef __OBJC__
#import <Foundation/Foundation.h>
#endif
#include <os/lock.h>
#include <libkern/OSAtomic.h>
#include <CoreFoundation/CoreFoundation.h>

// os_unfair_lock (iOS 10) -> OSSpinLock (iOS 2). The system declarations are already included above, so the
// macros only change MtProtoKit's own uses.
#define os_unfair_lock OSSpinLock
#define os_unfair_lock_t OSSpinLock *
#undef OS_UNFAIR_LOCK_INIT
#define OS_UNFAIR_LOCK_INIT OS_SPINLOCK_INIT
#define os_unfair_lock_lock(lock) OSSpinLockLock(lock)
#define os_unfair_lock_unlock(lock) OSSpinLockUnlock(lock)
#define os_unfair_lock_trylock(lock) OSSpinLockTry(lock)

// CFAutorelease (iOS 7): KXLegacyCompat.m, built without ARC
#ifdef __cplusplus
extern "C" {
#endif
CFTypeRef KXCFAutorelease(CFTypeRef CF_RELEASES_ARGUMENT object);
#ifdef __cplusplus
}
#endif

#endif
