#import <Foundation/Foundation.h>
#import <EncryptionProvider/EncryptionProvider.h>

// kx7 iOS 6: MtProtoKit's big-number and RSA operations on libtommath (the main app uses BoringSSL, which does not
// build for iOS 6). RSA keys are PEM, "RSA PUBLIC KEY" (PKCS#1) or "PUBLIC KEY" (SubjectPublicKeyInfo).
@interface KXTomEncryptionProvider : NSObject <EncryptionProvider>

@end
