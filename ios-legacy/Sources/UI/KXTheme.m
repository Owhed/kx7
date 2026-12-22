#import "KXTheme.h"

@implementation KXTheme

+ (UIColor *)accentColor { return KXRGB(0x007aff); }
+ (UIColor *)textColor { return KXRGB(0x000000); }
+ (UIColor *)secondaryTextColor { return KXRGB(0x8e8e93); }
+ (UIColor *)separatorColor { return KXRGB(0xc8c7cc); }
+ (UIColor *)groupedBackgroundColor { return KXRGB(0xefeff4); }
+ (UIColor *)chatBackgroundColor { return KXRGB(0xd6e2ec); }
+ (UIColor *)incomingBubbleColor { return KXRGB(0xffffff); }
+ (UIColor *)outgoingBubbleColor { return KXRGB(0xe1ffc7); }
+ (UIColor *)outgoingSecondaryColor { return KXRGB(0x5fb85a); }
+ (UIColor *)unreadBadgeColor { return KXRGB(0x007aff); }

+ (UIImage *)imageWithColor:(UIColor *)color size:(CGSize)size {
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    [color setFill];
    UIRectFill(CGRectMake(0, 0, size.width, size.height));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)backButtonImage {
    // a chevron at the left, clear elsewhere; stretched over the title
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(22, 30), false, 0.0f);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(11, 7)];
    [path addLineToPoint:CGPointMake(3.5f, 15)];
    [path addLineToPoint:CGPointMake(11, 23)];
    path.lineWidth = 2.5f;
    path.lineCapStyle = kCGLineCapRound;
    path.lineJoinStyle = kCGLineJoinRound;
    [[self accentColor] setStroke];
    [path stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image resizableImageWithCapInsets:UIEdgeInsetsMake(0, 16, 0, 4)];
}

+ (void)applyAppearance {
    UIImage *white = [self imageWithColor:KXRGB(0xf7f7f7) size:CGSizeMake(1, 1)];
    UIImage *clear = [self imageWithColor:[UIColor clearColor] size:CGSizeMake(1, 1)];
    UIImage *hairline = [self imageWithColor:KXRGB(0xb2b2b2) size:CGSizeMake(1, 1)];

    UINavigationBar *bar = [UINavigationBar appearance];
    [bar setBackgroundImage:white forBarMetrics:UIBarMetricsDefault];
    [bar setShadowImage:hairline];
    [bar setTitleTextAttributes:@{
        UITextAttributeTextColor: [self textColor],
        UITextAttributeTextShadowColor: [UIColor clearColor],
        UITextAttributeFont: [UIFont boldSystemFontOfSize:17]
    }];

    UIBarButtonItem *item = [UIBarButtonItem appearance];
    [item setBackgroundImage:clear forState:UIControlStateNormal barMetrics:UIBarMetricsDefault];
    [item setBackgroundImage:clear forState:UIControlStateHighlighted barMetrics:UIBarMetricsDefault];
    [item setBackgroundImage:clear forState:UIControlStateNormal style:UIBarButtonItemStyleDone barMetrics:UIBarMetricsDefault];
    [item setBackButtonBackgroundImage:[self backButtonImage] forState:UIControlStateNormal barMetrics:UIBarMetricsDefault];
    [item setBackButtonTitlePositionAdjustment:UIOffsetMake(4, 0) forBarMetrics:UIBarMetricsDefault];
    NSDictionary *itemText = @{
        UITextAttributeTextColor: [self accentColor],
        UITextAttributeTextShadowColor: [UIColor clearColor],
        UITextAttributeFont: [UIFont systemFontOfSize:17]
    };
    [item setTitleTextAttributes:itemText forState:UIControlStateNormal];
    [item setTitleTextAttributes:@{
        UITextAttributeTextColor: [[self accentColor] colorWithAlphaComponent:0.4f],
        UITextAttributeTextShadowColor: [UIColor clearColor]
    } forState:UIControlStateHighlighted];
    [item setTitleTextAttributes:@{
        UITextAttributeTextColor: [self secondaryTextColor],
        UITextAttributeTextShadowColor: [UIColor clearColor]
    } forState:UIControlStateDisabled];

    UITabBar *tabBar = [UITabBar appearance];
    [tabBar setBackgroundImage:white];
    [tabBar setShadowImage:hairline];
    [tabBar setSelectionIndicatorImage:clear];
    [tabBar setSelectedImageTintColor:[self accentColor]];
    UITabBarItem *tabItem = [UITabBarItem appearance];
    [tabItem setTitleTextAttributes:@{UITextAttributeTextColor: [self secondaryTextColor], UITextAttributeTextShadowColor: [UIColor clearColor]} forState:UIControlStateNormal];
    [tabItem setTitleTextAttributes:@{UITextAttributeTextColor: [self accentColor], UITextAttributeTextShadowColor: [UIColor clearColor]} forState:UIControlStateSelected];

    [[UISearchBar appearance] setBackgroundImage:[self imageWithColor:KXRGB(0xf0f0f0) size:CGSizeMake(1, 1)]];
    [[UISwitch appearance] setOnTintColor:[self accentColor]];
}

+ (UIImage *)tabIconNamed:(NSString *)name {
    CGSize size = CGSizeMake(30, 30);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    [[UIColor blackColor] set];
    if ([name isEqualToString:@"chats"]) {
        UIBezierPath *bubble = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 5, 24, 17) cornerRadius:8];
        [bubble fill];
        UIBezierPath *tail = [UIBezierPath bezierPath];
        [tail moveToPoint:CGPointMake(7, 19)];
        [tail addLineToPoint:CGPointMake(5, 27)];
        [tail addLineToPoint:CGPointMake(14, 21)];
        [tail closePath];
        [tail fill];
    } else if ([name isEqualToString:@"contacts"]) {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(10, 3, 10, 11)] fill];
        UIBezierPath *body = [UIBezierPath bezierPath];
        [body moveToPoint:CGPointMake(4, 27)];
        [body addCurveToPoint:CGPointMake(26, 27) controlPoint1:CGPointMake(4, 13) controlPoint2:CGPointMake(26, 13)];
        [body closePath];
        [body fill];
    } else {
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextTranslateCTM(context, 15, 15);
        for (int i = 0; i < 8; i++) {
            CGContextRotateCTM(context, (CGFloat)M_PI / 4);
            UIRectFill(CGRectMake(-2.5f, -13, 5, 6));
        }
        UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(-9, -9, 18, 18)];
        [ring appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(-4, -4, 8, 8)]];
        ring.usesEvenOddFillRule = true;
        [ring fill];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)bubbleImageOutgoing:(bool)outgoing {
    static UIImage *images[2];
    int index = outgoing ? 1 : 0;
    if (images[index] != nil) {
        return images[index];
    }
    // 40x34 rounded rectangle with a small tail at the bottom corner
    CGSize size = CGSizeMake(42, 34);
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (outgoing) {
        CGContextTranslateCTM(context, size.width, 0);
        CGContextScaleCTM(context, -1, 1);
    }
    UIColor *fill = outgoing ? [self outgoingBubbleColor] : [self incomingBubbleColor];
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(6, 0, 36, 33) cornerRadius:15];
    UIBezierPath *tail = [UIBezierPath bezierPath];
    [tail moveToPoint:CGPointMake(0, 33)];
    [tail addQuadCurveToPoint:CGPointMake(8, 21) controlPoint:CGPointMake(7, 31)];
    [tail addLineToPoint:CGPointMake(16, 31)];
    [tail addQuadCurveToPoint:CGPointMake(0, 33) controlPoint:CGPointMake(8, 34)];
    [path appendPath:tail];
    CGContextSetShadowWithColor(context, CGSizeMake(0, 1), 0, [[UIColor colorWithWhite:0 alpha:0.12f] CGColor]);
    [fill setFill];
    [path fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    UIEdgeInsets caps = outgoing ? UIEdgeInsetsMake(16, 17, 16, 23) : UIEdgeInsetsMake(16, 23, 16, 17);
    images[index] = [image resizableImageWithCapInsets:caps];
    return images[index];
}

+ (UIImage *)badgeImageWithColor:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), false, 0.0f);
    [color setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 20, 20) cornerRadius:10] fill];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return [image resizableImageWithCapInsets:UIEdgeInsetsMake(10, 10, 10, 10)];
}

+ (UIImage *)checkmarkImageDouble:(bool)isDouble color:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(isDouble ? 17 : 12, 10), false, 0.0f);
    [color setStroke];
    for (int i = 0; i < (isDouble ? 2 : 1); i++) {
        CGFloat x = i * 5;
        UIBezierPath *path = [UIBezierPath bezierPath];
        if (i == 0) {
            [path moveToPoint:CGPointMake(1 + x, 5)];
            [path addLineToPoint:CGPointMake(4 + x, 8.5f)];
        } else {
            [path moveToPoint:CGPointMake(4 + x, 8.5f)];
        }
        [path addLineToPoint:CGPointMake(11 + x, 1)];
        path.lineWidth = 1.5f;
        path.lineCapStyle = kCGLineCapRound;
        [path stroke];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)clockImageWithColor:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(11, 11), false, 0.0f);
    [color setStroke];
    UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.75f, 0.75f, 9.5f, 9.5f)];
    circle.lineWidth = 1.2f;
    [circle stroke];
    UIBezierPath *hands = [UIBezierPath bezierPath];
    [hands moveToPoint:CGPointMake(5.5f, 2.5f)];
    [hands addLineToPoint:CGPointMake(5.5f, 5.5f)];
    [hands addLineToPoint:CGPointMake(7.5f, 6.5f)];
    hands.lineWidth = 1.2f;
    [hands stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)attachIcon {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(26, 26), false, 0.0f);
    [KXRGB(0x858e99) setStroke];
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(3, 6, 20, 15) cornerRadius:3];
    path.lineWidth = 1.6f;
    [path stroke];
    UIBezierPath *lens = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(8.5f, 9, 9, 9)];
    lens.lineWidth = 1.6f;
    [lens stroke];
    UIRectFill(CGRectMake(9, 3.5f, 8, 2.5f));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)sendIcon {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30, 30), false, 0.0f);
    [[self accentColor] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 30, 30)] fill];
    [[UIColor whiteColor] setStroke];
    UIBezierPath *arrow = [UIBezierPath bezierPath];
    [arrow moveToPoint:CGPointMake(15, 22)];
    [arrow addLineToPoint:CGPointMake(15, 8.5f)];
    [arrow moveToPoint:CGPointMake(9.5f, 14)];
    [arrow addLineToPoint:CGPointMake(15, 8.5f)];
    [arrow addLineToPoint:CGPointMake(20.5f, 14)];
    arrow.lineWidth = 2.4f;
    arrow.lineCapStyle = kCGLineCapRound;
    arrow.lineJoinStyle = kCGLineJoinRound;
    [arrow stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)micIcon {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(30, 30), false, 0.0f);
    UIColor *color = [self accentColor];
    [color setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(11, 4, 8, 14) cornerRadius:4] fill];
    [color setStroke];
    UIBezierPath *arc = [UIBezierPath bezierPathWithArcCenter:CGPointMake(15, 13) radius:7.5f startAngle:0 endAngle:(CGFloat)M_PI clockwise:YES];
    [arc moveToPoint:CGPointMake(15, 20.5f)];
    [arc addLineToPoint:CGPointMake(15, 25)];
    [arc moveToPoint:CGPointMake(11, 25.5f)];
    [arc addLineToPoint:CGPointMake(19, 25.5f)];
    arc.lineWidth = 2;
    arc.lineCapStyle = kCGLineCapRound;
    [arc stroke];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIImage *)voiceGlyphPlaying:(bool)playing {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), false, 0.0f);
    [[UIColor whiteColor] setFill];
    if (playing) {
        UIRectFill(CGRectMake(4, 3, 4.5f, 14));
        UIRectFill(CGRectMake(11.5f, 3, 4.5f, 14));
    } else {
        UIBezierPath *triangle = [UIBezierPath bezierPath];
        [triangle moveToPoint:CGPointMake(6, 3)];
        [triangle addLineToPoint:CGPointMake(17, 10)];
        [triangle addLineToPoint:CGPointMake(6, 17)];
        [triangle closePath];
        [triangle fill];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

+ (UIButton *)filledButtonWithTitle:(NSString *)title {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(20, 20), false, 0.0f);
    [[self accentColor] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 20, 20) cornerRadius:8] fill];
    UIImage *background = [UIGraphicsGetImageFromCurrentImageContext() resizableImageWithCapInsets:UIEdgeInsetsMake(9, 9, 9, 9)];
    UIGraphicsEndImageContext();
    [button setBackgroundImage:background forState:UIControlStateNormal];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [button setTitleColor:[UIColor colorWithWhite:1 alpha:0.6f] forState:UIControlStateHighlighted];
    button.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    return button;
}

+ (void)showAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:title message:message delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil];
    [alert show];
}

+ (NSString *)describeError:(NSString *)errorDescription {
    NSDictionary *known = @{
        @"PHONE_NUMBER_INVALID": @"Неверный номер телефона.",
        @"PHONE_CODE_INVALID": @"Неверный код.",
        @"PHONE_CODE_EXPIRED": @"Код устарел. Запросите новый.",
        @"PHONE_CODE_EMPTY": @"Введите код.",
        @"PHONE_NUMBER_BANNED": @"Этот номер заблокирован в Telegram.",
        @"PHONE_NUMBER_FLOOD": @"Слишком много попыток. Попробуйте позже.",
        @"PASSWORD_HASH_INVALID": @"Неверный пароль.",
        @"FIRSTNAME_INVALID": @"Введите имя.",
        @"API_ID_INVALID": @"Сборка без ключей API: kx7 не может войти.",
        @"API_ID_PUBLISHED_FLOOD": @"Ключи API заблокированы.",
        @"SRP_ID_INVALID": @"Попробуйте ввести пароль ещё раз.",
        @"MESSAGE_TOO_LONG": @"Сообщение слишком длинное.",
        @"CHAT_WRITE_FORBIDDEN": @"Вы не можете писать в этот чат.",
        @"USER_IS_BLOCKED": @"Пользователь вас заблокировал."
    };
    if (errorDescription == nil) {
        return @"Нет соединения с сервером.";
    }
    if (known[errorDescription] != nil) {
        return known[errorDescription];
    }
    if ([errorDescription hasPrefix:@"FLOOD_WAIT_"]) {
        int seconds = [[errorDescription substringFromIndex:11] intValue];
        if (seconds >= 3600) {
            return [NSString stringWithFormat:@"Слишком много попыток. Подождите %d ч.", (seconds + 3599) / 3600];
        }
        return [NSString stringWithFormat:@"Слишком много попыток. Подождите %d мин.", MAX(1, (seconds + 59) / 60)];
    }
    return errorDescription;
}

@end
