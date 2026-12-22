#import <UIKit/UIKit.h>

@class KXTLObject;

// Login: phone number -> code -> (cloud password) or (sign up). Each screen is a short form: a title, a hint,
// fields in a white card, and "Далее" in the navigation bar.
@interface KXFormController : UIViewController <UITextFieldDelegate>

@property (nonatomic, strong, readonly) UILabel *titleLabel;
@property (nonatomic, strong, readonly) UILabel *hintLabel;
@property (nonatomic, strong, readonly) UILabel *footerLabel;
@property (nonatomic, strong, readonly) NSArray *fields;
@property (nonatomic) bool busy;

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint fieldCount:(int)count;
- (void)next;                  // subclasses
- (void)fieldsChanged;         // subclasses
- (void)failWithError:(NSString *)errorDescription;

@end

@interface KXPhoneController : KXFormController
@end

@interface KXCodeController : KXFormController
- (instancetype)initWithPhone:(NSString *)phone sentCode:(KXTLObject *)sentCode;
@end

@interface KXPasswordController : KXFormController
- (instancetype)initWithAccountPassword:(KXTLObject *)password;
@end

@interface KXSignUpController : KXFormController
- (instancetype)initWithPhone:(NSString *)phone codeHash:(NSString *)codeHash;
@end
