#import "host_compat.h"

@implementation NSData (KXHostBase64)

- (id)initWithBase64Encoding:(NSString *)string {
    return [self initWithBase64EncodedString:string options:NSDataBase64DecodingIgnoreUnknownCharacters];
}

- (NSString *)base64Encoding {
    return [self base64EncodedStringWithOptions:0];
}

@end
