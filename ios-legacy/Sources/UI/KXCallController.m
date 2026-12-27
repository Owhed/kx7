#import "KXCallController.h"

#import <AudioToolbox/AudioToolbox.h>
#import "KXTheme.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXCalls.h"

@implementation KXCallController {
    NSString *_peer;
    UIImageView *_avatarView;
    UILabel *_nameLabel;
    UILabel *_statusLabel;
    UILabel *_noteLabel;
    UIButton *_declineButton;
    UILabel *_declineLabel;
    NSTimer *_vibrateTimer;
}

- (instancetype)initWithPeer:(NSString *)peer callId:(int64_t)callId {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _peer = peer;
        _callId = callId;
        self.wantsFullScreenLayout = true;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)dealloc {
    [_vibrateTimer invalidate];
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    // the blue-violet gradient of the modern call screen
    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.frame = view.bounds;
    gradient.colors = @[(id)[KXRGB(0x20a4d7) CGColor], (id)[KXRGB(0x3f8bea) CGColor], (id)[KXRGB(0x8148ec) CGColor]];
    [view.layer addSublayer:gradient];
    self.view = view;

    __weak KXCallController *weakSelf = self;
    _avatarView = [[UIImageView alloc] init];
    _avatarView.image = [[KXFiles shared] avatarForPeer:_peer side:120 completion:^(UIImage *image) {
        KXCallController *strongSelf = weakSelf;
        if (strongSelf != nil) {
            strongSelf->_avatarView.image = image;
        }
    }];
    [view addSubview:_avatarView];
    _nameLabel = [self label:[UIFont systemFontOfSize:28] alpha:1.0f];
    _nameLabel.text = [KXPeers titleForPeer:_peer];
    _statusLabel = [self label:[UIFont systemFontOfSize:17] alpha:0.8f];
    _statusLabel.text = @"Входящий звонок";
    _noteLabel = [self label:[UIFont systemFontOfSize:14] alpha:0.75f];
    _noteLabel.numberOfLines = 0;
    _noteLabel.text = @"Ответить можно в Telegram на другом устройстве: kx7 для iOS 6 не умеет разговаривать, современные звонки работают только на новых iOS.";
    _declineButton = [UIButton buttonWithType:UIButtonTypeCustom];
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(70, 70), false, 0.0f);
    [KXRGB(0xff3b30) setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 70, 70)] fill];
    // a handset turned down
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(context, 35, 37);
    CGContextRotateCTM(context, (CGFloat)(M_PI * 0.75));
    [[UIColor whiteColor] setFill];
    UIBezierPath *handset = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-4, -15, 8, 30) cornerRadius:4];
    [handset appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-4, -17, 13, 9) cornerRadius:4]];
    [handset appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(-4, 8, 13, 9) cornerRadius:4]];
    [handset fill];
    [_declineButton setImage:UIGraphicsGetImageFromCurrentImageContext() forState:UIControlStateNormal];
    UIGraphicsEndImageContext();
    [_declineButton addTarget:self action:@selector(decline) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_declineButton];
    _declineLabel = [self label:[UIFont systemFontOfSize:14] alpha:1.0f];
    _declineLabel.text = @"Отклонить";
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(callEnded:) name:KXCallEndedNotification object:nil];
}

- (UILabel *)label:(UIFont *)font alpha:(CGFloat)alpha {
    UILabel *label = [[UILabel alloc] init];
    label.font = font;
    label.textColor = [UIColor colorWithWhite:1.0f alpha:alpha];
    label.backgroundColor = [UIColor clearColor];
    label.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:label];
    return label;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.view.bounds.size;
    _avatarView.frame = CGRectMake(floorf((float)(size.width - 120) / 2), 70, 120, 120);
    _nameLabel.frame = CGRectMake(16, 204, size.width - 32, 34);
    _statusLabel.frame = CGRectMake(16, 240, size.width - 32, 22);
    CGSize note = [_noteLabel.text sizeWithFont:_noteLabel.font constrainedToSize:CGSizeMake(size.width - 60, 200) lineBreakMode:NSLineBreakByWordWrapping];
    _noteLabel.frame = CGRectMake(30, 280, size.width - 60, ceilf((float)note.height));
    _declineButton.frame = CGRectMake(floorf((float)(size.width - 70) / 2), size.height - 140, 70, 70);
    _declineLabel.frame = CGRectMake(16, size.height - 64, size.width - 32, 20);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self vibrate];
    _vibrateTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 target:self selector:@selector(vibrate) userInfo:nil repeats:true];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_vibrateTimer invalidate];
    _vibrateTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)vibrate {
    AudioServicesPlayAlertSound(kSystemSoundID_Vibrate);
}

- (void)decline {
    [[KXCalls shared] declineRingingCall];
}

- (void)callEnded:(NSNotification *)notification {
    if ([notification.userInfo[@"id"] longLongValue] == _callId) {
        [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
    }
}

@end
