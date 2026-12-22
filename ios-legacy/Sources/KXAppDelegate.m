#import "KXAppDelegate.h"

#import "KXTheme.h"
#import "KXNetwork.h"
#import "KXAccount.h"
#import "KXAuthControllers.h"
#import "KXDialogsController.h"
#import "KXProfileController.h"
#import "KXCalls.h"
#import "KXCallController.h"
#import "KXTL.h"

@implementation KXAppDelegate

- (BOOL)application:(UIApplication *)__unused application didFinishLaunchingWithOptions:(NSDictionary *)__unused launchOptions {
    [KXTheme applyAppearance];
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.backgroundColor = [UIColor whiteColor];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(accountChanged:) name:KXAccountStateChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(incomingCall:) name:KXIncomingCallNotification object:nil];
    [[KXAccount shared] start];
    [self showRoot];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)showRoot {
    UIViewController *root;
    if ([KXAccount shared].isLoggedIn) {
        UITabBarController *tabs = [[UITabBarController alloc] init];
        UINavigationController *chats = [[UINavigationController alloc] initWithRootViewController:[[KXDialogsController alloc] initWithStyle:UITableViewStylePlain]];
        UINavigationController *contacts = [[UINavigationController alloc] initWithRootViewController:[[KXContactsController alloc] initWithStyle:UITableViewStylePlain]];
        UINavigationController *settings = [[UINavigationController alloc] initWithRootViewController:[[KXSettingsController alloc] initWithStyle:UITableViewStyleGrouped]];
        tabs.viewControllers = @[contacts, chats, settings];
        tabs.selectedIndex = 1;
        root = tabs;
    } else {
        root = [[UINavigationController alloc] initWithRootViewController:[[KXPhoneController alloc] init]];
    }
    if (self.window.rootViewController != nil) {
        [UIView transitionWithView:self.window duration:0.3 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
            BOOL animations = [UIView areAnimationsEnabled];
            [UIView setAnimationsEnabled:NO];
            self.window.rootViewController = root;
            [UIView setAnimationsEnabled:animations];
        } completion:nil];
    } else {
        self.window.rootViewController = root;
    }
}

- (void)incomingCall:(NSNotification *)notification {
    UIViewController *top = self.window.rootViewController;
    while (top.presentedViewController != nil) {
        top = top.presentedViewController;
    }
    if ([top isKindOfClass:[KXCallController class]]) {
        return;
    }
    KXTLObject *call = notification.userInfo[@"call"];
    [top presentViewController:[[KXCallController alloc] initWithPeer:notification.userInfo[@"peer"] callId:[call int64:@"id"]] animated:true completion:nil];
}

- (void)accountChanged:(NSNotification *)__unused notification {
    bool loggedIn = [KXAccount shared].isLoggedIn;
    bool showingTabs = [self.window.rootViewController isKindOfClass:[UITabBarController class]];
    if (loggedIn != showingTabs) {
        [self showRoot];
    }
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    // keep the connection a little so a message being sent goes out, then let MtProtoKit sleep
    __block UIBackgroundTaskIdentifier task = [application beginBackgroundTaskWithExpirationHandler:^{
        [[KXNetwork shared] pause];
        [application endBackgroundTask:task];
        task = UIBackgroundTaskInvalid;
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(20 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (task != UIBackgroundTaskInvalid && application.applicationState == UIApplicationStateBackground) {
            [[KXNetwork shared] pause];
            [application endBackgroundTask:task];
            task = UIBackgroundTaskInvalid;
        }
    });
}

- (void)applicationWillEnterForeground:(UIApplication *)__unused application {
    [[KXNetwork shared] resume];
}

@end
