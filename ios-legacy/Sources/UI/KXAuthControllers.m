#import "KXAuthControllers.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXSRP.h"
#import "KXAccount.h"

static void KXFinishLogin(KXTLObject *authorization) {
    [[KXAccount shared] didLoginWithAuthorization:authorization];
}

@implementation KXFormController {
    UIScrollView *_scrollView;
    UIView *_card;
    NSMutableArray *_separators;
    UIActivityIndicatorView *_spinner;
    NSString *_title;
    NSString *_hint;
    int _count;
}

- (instancetype)initWithTitle:(NSString *)title hint:(NSString *)hint fieldCount:(int)count {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _title = title;
        _hint = hint;
        _count = count;
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Далее" style:UIBarButtonItemStyleDone target:self action:@selector(next)];
    }
    return self;
}

- (void)loadView {
    _scrollView = [[UIScrollView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    _scrollView.backgroundColor = [KXTheme groupedBackgroundColor];
    _scrollView.alwaysBounceVertical = true;
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.view = _scrollView;

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.font = [UIFont systemFontOfSize:26];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.text = _title;
    [_scrollView addSubview:_titleLabel];

    _hintLabel = [[UILabel alloc] init];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.font = [UIFont systemFontOfSize:15];
    _hintLabel.textColor = [KXTheme secondaryTextColor];
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.numberOfLines = 0;
    _hintLabel.text = _hint;
    [_scrollView addSubview:_hintLabel];

    _card = [[UIView alloc] init];
    _card.backgroundColor = [UIColor whiteColor];
    [_scrollView addSubview:_card];

    NSMutableArray *fields = [[NSMutableArray alloc] init];
    _separators = [[NSMutableArray alloc] init];
    for (int i = 0; i < _count; i++) {
        UITextField *field = [[UITextField alloc] init];
        field.font = [UIFont systemFontOfSize:18];
        field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
        field.delegate = self;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        [field addTarget:self action:@selector(fieldsChanged) forControlEvents:UIControlEventEditingChanged];
        [_card addSubview:field];
        [fields addObject:field];
        UIView *separator = [[UIView alloc] init];
        separator.backgroundColor = [KXTheme separatorColor];
        [_card addSubview:separator];
        [_separators addObject:separator];
    }
    _fields = fields;

    _footerLabel = [[UILabel alloc] init];
    _footerLabel.backgroundColor = [UIColor clearColor];
    _footerLabel.font = [UIFont systemFontOfSize:14];
    _footerLabel.textColor = [KXTheme secondaryTextColor];
    _footerLabel.textAlignment = NSTextAlignmentCenter;
    _footerLabel.numberOfLines = 0;
    [_scrollView addSubview:_footerLabel];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleGray];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat y = 24;
    _titleLabel.frame = CGRectMake(16, y, width - 32, 32);
    y += 40;
    CGSize hintSize = [_hintLabel.text sizeWithFont:_hintLabel.font constrainedToSize:CGSizeMake(width - 40, 200) lineBreakMode:NSLineBreakByWordWrapping];
    _hintLabel.frame = CGRectMake(20, y, width - 40, ceilf((float)hintSize.height));
    y += ceilf((float)hintSize.height) + 20;
    CGFloat rowHeight = 48;
    _card.frame = CGRectMake(0, y, width, rowHeight * _count);
    CGFloat scale = [UIScreen mainScreen].scale;
    for (int i = 0; i < _count; i++) {
        [_fields[i] setFrame:CGRectMake(16, rowHeight * i, width - 24, rowHeight)];
        CGFloat inset = i == _count - 1 ? 0 : 16;
        [_separators[i] setFrame:CGRectMake(inset, rowHeight * (i + 1) - 1 / scale, width - inset, 1 / scale)];
    }
    y += rowHeight * _count + 14;
    CGSize footerSize = [_footerLabel.text ?: @"" sizeWithFont:_footerLabel.font constrainedToSize:CGSizeMake(width - 40, 300) lineBreakMode:NSLineBreakByWordWrapping];
    _footerLabel.frame = CGRectMake(20, y, width - 40, ceilf((float)footerSize.height));
    y += footerSize.height + 20;
    _scrollView.contentSize = CGSizeMake(width, y);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self fieldsChanged];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_busy) {
        [_fields.firstObject becomeFirstResponder];
    }
}

- (void)setBusy:(bool)busy {
    _busy = busy;
    if (busy) {
        [_spinner startAnimating];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_spinner];
    } else {
        [_spinner stopAnimating];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Далее" style:UIBarButtonItemStyleDone target:self action:@selector(next)];
        [self fieldsChanged];
    }
    for (UITextField *field in _fields) {
        field.enabled = !busy;
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    NSUInteger index = [_fields indexOfObject:textField];
    if (index + 1 < _fields.count) {
        [_fields[index + 1] becomeFirstResponder];
    } else if (self.navigationItem.rightBarButtonItem.enabled && !_busy) {
        [self next];
    }
    return false;
}

- (void)next {
}

- (void)fieldsChanged {
}

- (void)failWithError:(NSString *)errorDescription {
    self.busy = false;
    [KXTheme showAlertWithTitle:nil message:[KXTheme describeError:errorDescription]];
    [_fields.firstObject becomeFirstResponder];
}

@end

// --- phone

@implementation KXPhoneController

- (instancetype)init {
    self = [super initWithTitle:@"Ваш телефон" hint:@"Проверьте код страны и введите свой номер телефона." fieldCount:2];
    if (self != nil) {
        self.title = @"kx7";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITextField *code = self.fields[0];
    code.keyboardType = UIKeyboardTypePhonePad;
    code.placeholder = @"Код страны";
    NSString *country = [[[NSLocale currentLocale] objectForKey:NSLocaleCountryCode] uppercaseString];
    NSDictionary *codes = @{@"RU": @"+7", @"KZ": @"+7", @"UA": @"+380", @"BY": @"+375", @"UZ": @"+998", @"KG": @"+996", @"TJ": @"+992", @"AM": @"+374", @"AZ": @"+994", @"GE": @"+995", @"MD": @"+373", @"US": @"+1", @"DE": @"+49", @"TR": @"+90"};
    code.text = codes[country ?: @""] ?: @"+7";
    UITextField *phone = self.fields[1];
    phone.keyboardType = UIKeyboardTypePhonePad;
    phone.placeholder = @"Номер телефона";
    self.footerLabel.text = @"kx7 для iOS 6. Создатель @owhed, создатель идеи @y0kx7.";
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self.fields[1] becomeFirstResponder];
}

- (NSString *)phoneNumber {
    NSString *all = [NSString stringWithFormat:@"%@%@", [self.fields[0] text], [self.fields[1] text]];
    NSMutableString *digits = [[NSMutableString alloc] init];
    for (NSUInteger i = 0; i < all.length; i++) {
        unichar c = [all characterAtIndex:i];
        if (c >= '0' && c <= '9') {
            [digits appendFormat:@"%C", c];
        }
    }
    return digits;
}

- (void)fieldsChanged {
    self.navigationItem.rightBarButtonItem.enabled = [self phoneNumber].length >= 7;
}

- (void)next {
    NSString *phone = [self phoneNumber];
    if (phone.length < 7) {
        return;
    }
    KXNetwork *network = [KXNetwork shared];
    if (network.apiId == 0) {
        [KXTheme showAlertWithTitle:@"Нет ключей API" message:@"Эта сборка kx7 сделана без api_id и api_hash, поэтому войти нельзя. Ключи берутся из секретов репозитория при сборке в GitHub Actions."];
        return;
    }
    self.busy = true;
    NSDictionary *args = @{@"phone_number": phone, @"api_id": @(network.apiId), @"api_hash": network.apiHash ?: @"", @"settings": [KXTLObject objectWithPredicate:@"codeSettings"]};
    __block bool answered = false;
    id token = [network call:@"auth.sendCode" args:args completion:^(KXTLObject *sentCode, MTRpcError *error) {
        answered = true;
        if (sentCode == nil) {
            [self failWithError:error.errorDescription];
            return;
        }
        self.busy = false;
        if ([sentCode is:@"auth.sentCodeSuccess"]) {
            KXFinishLogin([sentCode object:@"authorization"]);
        } else if ([sentCode is:@"auth.sentCode"]) {
            [self.navigationController pushViewController:[[KXCodeController alloc] initWithPhone:phone sentCode:sentCode] animated:true];
        } else {
            [KXTheme showAlertWithTitle:nil message:@"Telegram просит оплату за вход с этого номера. kx7 так не умеет."];
        }
    }];
    // never spin forever: after a minute say so and let them try again
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!answered && self.busy) {
            [network cancel:token];
            self.busy = false;
            [KXTheme showAlertWithTitle:@"Нет ответа от Telegram" message:@"Проверьте интернет (Wi-Fi) и дату и время в настройках устройства, затем нажмите «Далее» ещё раз."];
        }
    });
}

@end

// --- code

@implementation KXCodeController {
    NSString *_phone;
    KXTLObject *_sentCode;
    int _length;
}

- (instancetype)initWithPhone:(NSString *)phone sentCode:(KXTLObject *)sentCode {
    KXTLObject *type = [sentCode object:@"type"];
    NSString *hint;
    if ([type is:@"auth.sentCodeTypeApp"]) {
        hint = @"Мы отправили код в Telegram на другом вашем устройстве.";
    } else if ([type is:@"auth.sentCodeTypeSms"] || [type is:@"auth.sentCodeTypeSmsWord"] || [type is:@"auth.sentCodeTypeSmsPhrase"]) {
        hint = [NSString stringWithFormat:@"Мы отправили SMS с кодом на номер +%@.", phone];
    } else if ([type is:@"auth.sentCodeTypeCall"]) {
        hint = @"Мы позвоним вам и продиктуем код.";
    } else if ([type is:@"auth.sentCodeTypeEmailCode"]) {
        hint = [NSString stringWithFormat:@"Мы отправили код на почту %@.", [type string:@"email_pattern"] ?: @""];
    } else if ([type is:@"auth.sentCodeTypeFragmentSms"]) {
        hint = @"Код придёт в приложение Fragment.";
    } else {
        hint = @"Введите код, который пришёл вам.";
    }
    self = [super initWithTitle:[NSString stringWithFormat:@"+%@", phone] hint:hint fieldCount:1];
    if (self != nil) {
        _phone = phone;
        _sentCode = sentCode;
        _length = [type int32:@"length"];
        self.title = @"Код";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITextField *field = self.fields[0];
    field.keyboardType = UIKeyboardTypeNumberPad;
    field.placeholder = @"Код";
    field.textAlignment = NSTextAlignmentCenter;
    field.font = [UIFont systemFontOfSize:24];
}

- (void)fieldsChanged {
    NSString *code = [self.fields[0] text];
    self.navigationItem.rightBarButtonItem.enabled = code.length > 0;
    if (_length > 0 && (int)code.length == _length && !self.busy) {
        [self next];
    }
}

- (void)next {
    NSString *code = [self.fields[0] text];
    if (code.length == 0) {
        return;
    }
    self.busy = true;
    NSDictionary *args = @{@"phone_number": _phone, @"phone_code_hash": [_sentCode string:@"phone_code_hash"] ?: @"", @"phone_code": code};
    [[KXNetwork shared] call:@"auth.signIn" args:args completion:^(KXTLObject *authorization, MTRpcError *error) {
        if (authorization == nil) {
            if ([error.errorDescription isEqualToString:@"SESSION_PASSWORD_NEEDED"]) {
                [self askPassword];
            } else {
                [(UITextField *)self.fields[0] setText:@""];
                [self failWithError:error.errorDescription];
            }
            return;
        }
        self.busy = false;
        if ([authorization is:@"auth.authorizationSignUpRequired"]) {
            [self.navigationController pushViewController:[[KXSignUpController alloc] initWithPhone:self->_phone codeHash:[self->_sentCode string:@"phone_code_hash"]] animated:true];
        } else {
            KXFinishLogin(authorization);
        }
    }];
}

- (void)askPassword {
    [[KXNetwork shared] call:@"account.getPassword" args:nil completion:^(KXTLObject *password, MTRpcError *error) {
        if (password == nil) {
            [self failWithError:error.errorDescription];
            return;
        }
        self.busy = false;
        [self.navigationController pushViewController:[[KXPasswordController alloc] initWithAccountPassword:password] animated:true];
    }];
}

@end

// --- cloud password

@implementation KXPasswordController {
    KXTLObject *_password;
}

- (instancetype)initWithAccountPassword:(KXTLObject *)password {
    self = [super initWithTitle:@"Облачный пароль" hint:@"У вас включена двухэтапная аутентификация. Введите пароль от аккаунта." fieldCount:1];
    if (self != nil) {
        _password = password;
        self.title = @"Пароль";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITextField *field = self.fields[0];
    field.secureTextEntry = true;
    field.placeholder = @"Пароль";
    NSString *hint = [_password string:@"hint"];
    if (hint.length > 0) {
        self.footerLabel.text = [NSString stringWithFormat:@"Подсказка: %@", hint];
    }
}

- (void)fieldsChanged {
    self.navigationItem.rightBarButtonItem.enabled = [self.fields[0] text].length > 0;
}

- (void)next {
    NSString *text = [self.fields[0] text];
    if (text.length == 0) {
        return;
    }
    self.busy = true;
    self.footerLabel.text = @"Проверяю пароль. На старом iPhone это может занять до минуты.";
    [self.view setNeedsLayout];
    KXTLObject *accountPassword = _password;
    KXNetwork *network = [KXNetwork shared];
    id provider = network.encryptionProvider;
    id keychain = network.keychain;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        KXTLObject *check = KXSRPCheckPassword(accountPassword, text, provider, keychain);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.footerLabel.text = nil;
            [self.view setNeedsLayout];
            if (check == nil) {
                [self failWithError:@"Не удалось проверить пароль: сервер прислал неподдерживаемые параметры."];
                return;
            }
            [network call:@"auth.checkPassword" args:@{@"password": check} completion:^(KXTLObject *authorization, MTRpcError *error) {
                if (authorization == nil) {
                    [(UITextField *)self.fields[0] setText:@""];
                    if ([error.errorDescription isEqualToString:@"SRP_ID_INVALID"]) {
                        // the server's parameters changed: take fresh ones
                        [network call:@"account.getPassword" args:nil completion:^(KXTLObject *fresh, __unused MTRpcError *e) {
                            if (fresh != nil) {
                                self->_password = fresh;
                            }
                        }];
                    }
                    [self failWithError:error.errorDescription];
                    return;
                }
                self.busy = false;
                KXFinishLogin(authorization);
            }];
        });
    });
}

@end

// --- sign up

@implementation KXSignUpController {
    NSString *_phone;
    NSString *_codeHash;
}

- (instancetype)initWithPhone:(NSString *)phone codeHash:(NSString *)codeHash {
    self = [super initWithTitle:@"Ваше имя" hint:@"Этот номер ещё не зарегистрирован в Telegram. Введите имя, чтобы создать аккаунт." fieldCount:2];
    if (self != nil) {
        _phone = phone;
        _codeHash = codeHash ?: @"";
        self.title = @"Регистрация";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.fields[0] setPlaceholder:@"Имя"];
    [self.fields[1] setPlaceholder:@"Фамилия (необязательно)"];
    for (UITextField *field in self.fields) {
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
    }
}

- (void)fieldsChanged {
    self.navigationItem.rightBarButtonItem.enabled = [[self.fields[0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length > 0;
}

- (void)next {
    NSString *first = [[self.fields[0] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSString *last = [[self.fields[1] text] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] ?: @"";
    if (first.length == 0) {
        return;
    }
    self.busy = true;
    NSDictionary *args = @{@"phone_number": _phone, @"phone_code_hash": _codeHash, @"first_name": first, @"last_name": last};
    [[KXNetwork shared] call:@"auth.signUp" args:args completion:^(KXTLObject *authorization, MTRpcError *error) {
        if (authorization == nil) {
            [self failWithError:error.errorDescription];
            return;
        }
        self.busy = false;
        KXFinishLogin(authorization);
    }];
}

@end
