#import "KXCredits.h"
#import <UIKit/UIKit.h>

void KXOpenTelegramUsername(NSString *username) {
    UIApplication *application = [UIApplication sharedApplication];
    NSURL *appURL = [NSURL URLWithString:[@"tg://resolve?domain=" stringByAppendingString:username]];
    if ([application canOpenURL:appURL]) {
        [application openURL:appURL];
    } else {
        [application openURL:[NSURL URLWithString:[@"https://t.me/" stringByAppendingString:username]]];
    }
}
