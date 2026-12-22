// Host tests only: what Apple's SDK defines and GNUstep does not.
#ifndef __unused
#define __unused __attribute__((unused))
#endif
#include <dispatch/dispatch.h>
#ifdef __OBJC__
#import <Foundation/Foundation.h>
// iOS 4-era base64 that kx7 uses because iOS 6 lacks the NSDataBase64 options API (Tests/host_compat.m)
@interface NSData (KXHostBase64)
- (id)initWithBase64Encoding:(NSString *)string;
- (NSString *)base64Encoding;
@end
#endif
