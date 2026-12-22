#import "KXLegacyCompat.h"
#import <objc/message.h>
#import <objc/runtime.h>

CFTypeRef KXCFAutorelease(CFTypeRef object) {
    if (object == NULL) {
        return NULL;
    }
    // [object autorelease] under ARC
    id value = (__bridge id)object;
    ((id (*)(id, SEL))objc_msgSend)(value, sel_registerName("autorelease"));
    return object;
}
