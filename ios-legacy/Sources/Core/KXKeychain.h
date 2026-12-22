#import <Foundation/Foundation.h>
#import <MtProtoKit/MTKeychain.h>

// MtProtoKit's keys and server settings, kept in a file in Library (iOS 6 has no shared keychain we can rely on
// for a re-signed app). Values are NSCoding objects.
@interface KXKeychain : NSObject <MTKeychain>

- (instancetype)initWithPath:(NSString *)path;
- (void)removeAll;

@end
