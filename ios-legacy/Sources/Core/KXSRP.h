#import <Foundation/Foundation.h>

@class KXTLObject;

// The cloud password check (SRP-2048), the same computation as the main app's passwordKDF.
// `password` is account.password from account.getPassword; returns inputCheckPasswordSRP, or nil when the server's
// parameters are not safe or not supported. Slow on a 3GS (PBKDF2 with 100000 rounds): call off the main thread.
KXTLObject *KXSRPCheckPassword(KXTLObject *accountPassword, NSString *password, id encryptionProvider, id keychain);
