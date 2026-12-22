#import "KXStoryViewer.h"

#import <MediaPlayer/MediaPlayer.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXStore.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXStories.h"

static UIImage *KXStoryRing(bool unread, CGFloat side) {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(1.25f, 1.25f, side - 2.5f, side - 2.5f)];
    ring.lineWidth = unread ? 2.5f : 1.5f;
    if (unread) {
        // the green-blue ring of unseen stories
        CGContextSaveGState(context);
        CGContextAddPath(context, ring.CGPath);
        CGContextSetLineWidth(context, 2.5f);
        CGContextReplacePathWithStrokedPath(context);
        CGContextClip(context);
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        NSArray *colors = @[(id)[KXRGB(0x34c76f) CGColor], (id)[KXRGB(0x3dd2c6) CGColor], (id)[KXRGB(0x2a9ef1) CGColor]];
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
        CGContextDrawLinearGradient(context, gradient, CGPointMake(side, 0), CGPointMake(0, side), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);
        CGContextRestoreGState(context);
    } else {
        [KXRGB(0xc7c7cc) setStroke];
        [ring stroke];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

// --- the bar

@interface KXStoryCircle : UIControl
@property (nonatomic, strong) NSString *peer;
@property (nonatomic, strong) UIImageView *ringView;
@property (nonatomic, strong) UIImageView *avatarView;
@property (nonatomic, strong) UILabel *nameLabel;
@end

@implementation KXStoryCircle
@end

@implementation KXStoriesBar {
    UIScrollView *_scrollView;
    NSMutableArray *_circles;
    NSArray *_peers;
    UIView *_hairline;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = [UIColor whiteColor];
        _scrollView = [[UIScrollView alloc] initWithFrame:self.bounds];
        _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _scrollView.showsHorizontalScrollIndicator = false;
        _scrollView.scrollsToTop = false;
        _scrollView.alwaysBounceHorizontal = true;
        [self addSubview:_scrollView];
        _hairline = [[UIView alloc] init];
        _hairline.backgroundColor = [KXTheme separatorColor];
        [self addSubview:_hairline];
        _circles = [[NSMutableArray alloc] init];
    }
    return self;
}

- (bool)isEmpty {
    return [KXStories shared].peerStories.count == 0;
}

- (void)reload {
    NSMutableArray *peers = [[NSMutableArray alloc] init];
    for (KXTLObject *peerStories in [KXStories shared].peerStories) {
        NSString *peer = KXPeerKeyFromPeer([peerStories object:@"peer"]);
        if (peer != nil) {
            [peers addObject:peer];
        }
    }
    _peers = peers;
    for (UIView *circle in _circles) {
        [circle removeFromSuperview];
    }
    [_circles removeAllObjects];
    for (NSUInteger i = 0; i < peers.count; i++) {
        NSString *peer = peers[i];
        KXStoryCircle *circle = [[KXStoryCircle alloc] initWithFrame:CGRectMake(6 + i * 72, 6, 72, 82)];
        circle.peer = peer;
        circle.ringView = [[UIImageView alloc] initWithFrame:CGRectMake(5, 0, 62, 62)];
        circle.ringView.image = KXStoryRing([[KXStories shared] peerHasUnread:peer], 62);
        [circle addSubview:circle.ringView];
        circle.avatarView = [[UIImageView alloc] initWithFrame:CGRectMake(9, 4, 54, 54)];
        __weak UIImageView *avatarView = circle.avatarView;
        circle.avatarView.image = [[KXFiles shared] avatarForPeer:peer side:54 completion:^(UIImage *image) {
            avatarView.image = image;
        }];
        [circle addSubview:circle.avatarView];
        circle.nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 64, 72, 16)];
        circle.nameLabel.font = [UIFont systemFontOfSize:11];
        circle.nameLabel.textAlignment = NSTextAlignmentCenter;
        circle.nameLabel.backgroundColor = [UIColor clearColor];
        KXTLObject *user = KXPeerKeyKind(peer) == 'u' ? [[KXStore shared] userWithId:KXPeerKeyId(peer)] : nil;
        circle.nameLabel.text = [user flag:@"self"] ? @"Моя история" : (user != nil ? ([user string:@"first_name"] ?: [KXPeers titleForPeer:peer]) : [KXPeers titleForPeer:peer]);
        [circle addSubview:circle.nameLabel];
        [circle addTarget:self action:@selector(circleTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_scrollView addSubview:circle];
        [_circles addObject:circle];
    }
    _scrollView.contentSize = CGSizeMake(12 + peers.count * 72, self.bounds.size.height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = [UIScreen mainScreen].scale;
    _hairline.frame = CGRectMake(0, self.bounds.size.height - 1 / scale, self.bounds.size.width, 1 / scale);
}

- (void)circleTapped:(KXStoryCircle *)circle {
    NSUInteger index = [_peers indexOfObject:circle.peer];
    if (index == NSNotFound || self.controller == nil) {
        return;
    }
    KXStoryViewController *viewer = [[KXStoryViewController alloc] initWithPeers:_peers startIndex:index];
    [self.controller presentViewController:viewer animated:true completion:nil];
}

@end

// --- the viewer

@implementation KXStoryViewController {
    NSArray *_peers;
    NSUInteger _peerIndex;
    NSArray *_stories;
    NSUInteger _storyIndex;
    UIImageView *_imageView;
    MPMoviePlayerController *_player;
    UIView *_progressContainer;
    NSMutableArray *_progressBars;
    UIImageView *_avatarView;
    UILabel *_nameLabel;
    UILabel *_dateLabel;
    UILabel *_captionLabel;
    UIButton *_closeButton;
    UIActivityIndicatorView *_spinner;
    NSTimer *_timer;
    NSDate *_shownAt;
    NSTimeInterval _duration;
    bool _statusBarWasHidden;
    NSUInteger _loadToken;
}

- (instancetype)initWithPeers:(NSArray *)peers startIndex:(NSUInteger)index {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _peers = peers;
        _peerIndex = index;
        self.wantsFullScreenLayout = true;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_player stop];
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor blackColor];
    self.view = view;
    _imageView = [[UIImageView alloc] initWithFrame:view.bounds];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = true;
    _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view addSubview:_imageView];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _spinner.hidesWhenStopped = true;
    [view addSubview:_spinner];
    _progressContainer = [[UIView alloc] init];
    [view addSubview:_progressContainer];
    _progressBars = [[NSMutableArray alloc] init];
    _avatarView = [[UIImageView alloc] init];
    [view addSubview:_avatarView];
    _nameLabel = [self label:[UIFont boldSystemFontOfSize:15]];
    _dateLabel = [self label:[UIFont systemFontOfSize:13]];
    _dateLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7f];
    _captionLabel = [self label:[UIFont systemFontOfSize:15]];
    _captionLabel.numberOfLines = 0;
    _captionLabel.textAlignment = NSTextAlignmentCenter;
    _captionLabel.shadowColor = [UIColor colorWithWhite:0 alpha:0.6f];
    _captionLabel.shadowOffset = CGSizeMake(0, 1);
    _closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_closeButton setTitle:@"✕" forState:UIControlStateNormal];
    _closeButton.titleLabel.font = [UIFont systemFontOfSize:22];
    [_closeButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_closeButton];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
    [view addGestureRecognizer:tap];
    UISwipeGestureRecognizer *down = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(close)];
    down.direction = UISwipeGestureRecognizerDirectionDown;
    [view addGestureRecognizer:down];
    UISwipeGestureRecognizer *left = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(nextPeer)];
    left.direction = UISwipeGestureRecognizerDirectionLeft;
    [view addGestureRecognizer:left];
    UISwipeGestureRecognizer *right = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(previousPeer)];
    right.direction = UISwipeGestureRecognizerDirectionRight;
    [view addGestureRecognizer:right];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    hold.minimumPressDuration = 0.25;
    [view addGestureRecognizer:hold];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerFinished:) name:MPMoviePlayerPlaybackDidFinishNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerStateChanged:) name:MPMoviePlayerLoadStateDidChangeNotification object:nil];
}

- (UILabel *)label:(UIFont *)font {
    UILabel *label = [[UILabel alloc] init];
    label.font = font;
    label.textColor = [UIColor whiteColor];
    label.backgroundColor = [UIColor clearColor];
    [self.view addSubview:label];
    return label;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _statusBarWasHidden = [UIApplication sharedApplication].statusBarHidden;
    [[UIApplication sharedApplication] setStatusBarHidden:true withAnimation:UIStatusBarAnimationFade];
    if (_stories == nil) {
        [self openPeer:_peerIndex fromEnd:false];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:_statusBarWasHidden withAnimation:UIStatusBarAnimationFade];
    [_timer invalidate];
    _timer = nil;
    [_player stop];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.view.bounds.size;
    _spinner.center = CGPointMake(size.width / 2, size.height / 2);
    _progressContainer.frame = CGRectMake(8, 8, size.width - 16, 2);
    NSUInteger count = _progressBars.count;
    CGFloat gap = 3;
    CGFloat width = count > 0 ? (_progressContainer.bounds.size.width - gap * (count - 1)) / count : 0;
    for (NSUInteger i = 0; i < count; i++) {
        UIView *track = _progressBars[i];
        track.frame = CGRectMake(i * (width + gap), 0, width, 2);
    }
    [self updateProgress];
    _avatarView.frame = CGRectMake(10, 18, 34, 34);
    _nameLabel.frame = CGRectMake(52, 18, size.width - 110, 18);
    _dateLabel.frame = CGRectMake(52, 36, size.width - 110, 16);
    _closeButton.frame = CGRectMake(size.width - 50, 14, 44, 44);
    CGSize caption = [_captionLabel.text ?: @"" sizeWithFont:_captionLabel.font constrainedToSize:CGSizeMake(size.width - 32, 160) lineBreakMode:NSLineBreakByWordWrapping];
    _captionLabel.frame = CGRectMake(16, size.height - 24 - caption.height, size.width - 32, caption.height);
    _player.view.frame = self.view.bounds;
}

// --- navigation

- (void)openPeer:(NSUInteger)index fromEnd:(bool)fromEnd {
    if (index >= _peers.count) {
        [self close];
        return;
    }
    _peerIndex = index;
    NSString *peer = _peers[index];
    _nameLabel.text = [KXPeers titleForPeer:peer];
    __weak UIImageView *avatarView = _avatarView;
    _avatarView.image = [[KXFiles shared] avatarForPeer:peer side:34 completion:^(UIImage *image) {
        avatarView.image = image;
    }];
    NSArray *known = [[KXStories shared] storiesForPeer:peer];
    [self setStories:known fromEnd:fromEnd];
    NSUInteger token = ++_loadToken;
    [[KXStories shared] loadStoriesForPeer:peer completion:^(NSArray *stories) {
        if (token != self->_loadToken) {
            return;
        }
        int32_t currentId = self->_storyIndex < self->_stories.count ? [self->_stories[self->_storyIndex] int32:@"id"] : 0;
        self->_stories = stories;
        NSUInteger found = [stories indexOfObjectPassingTest:^BOOL(KXTLObject *story, __unused NSUInteger i, __unused BOOL *stop) {
            return [story int32:@"id"] == currentId;
        }];
        self->_storyIndex = found != NSNotFound ? found : 0;
        [self rebuildProgress];
        [self showStory];
    }];
}

- (void)setStories:(NSArray *)stories fromEnd:(bool)fromEnd {
    _stories = stories;
    NSString *peer = _peers[_peerIndex];
    int32_t maxRead = [[KXStories shared] maxReadIdForPeer:peer];
    _storyIndex = 0;
    if (fromEnd) {
        _storyIndex = stories.count > 0 ? stories.count - 1 : 0;
    } else {
        // start at the first unseen story
        for (NSUInteger i = 0; i < stories.count; i++) {
            if ([stories[i] int32:@"id"] > maxRead) {
                _storyIndex = i;
                break;
            }
        }
    }
    [self rebuildProgress];
    [self showStory];
}

- (void)rebuildProgress {
    for (UIView *bar in _progressBars) {
        [bar removeFromSuperview];
    }
    [_progressBars removeAllObjects];
    for (NSUInteger i = 0; i < _stories.count; i++) {
        UIView *track = [[UIView alloc] init];
        track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35f];
        track.layer.cornerRadius = 1;
        track.clipsToBounds = true;
        UIView *fill = [[UIView alloc] init];
        fill.backgroundColor = [UIColor whiteColor];
        fill.tag = 1;
        [track addSubview:fill];
        [_progressContainer addSubview:track];
        [_progressBars addObject:track];
    }
    [self.view setNeedsLayout];
}

- (void)updateProgress {
    double current = 0;
    if (_shownAt != nil && _duration > 0) {
        current = MIN(1.0, [[NSDate date] timeIntervalSinceDate:_shownAt] / _duration);
    }
    if (_player != nil && _player.duration > 0) {
        current = MIN(1.0, _player.currentPlaybackTime / _player.duration);
    }
    for (NSUInteger i = 0; i < _progressBars.count; i++) {
        UIView *track = _progressBars[i];
        UIView *fill = [track viewWithTag:1];
        double part = i < _storyIndex ? 1.0 : (i == _storyIndex ? current : 0.0);
        fill.frame = CGRectMake(0, 0, floorf((float)(track.bounds.size.width * part)), 2);
    }
}

- (void)tick {
    [self updateProgress];
    if (_player == nil && _shownAt != nil && [[NSDate date] timeIntervalSinceDate:_shownAt] >= _duration) {
        [self next];
    }
}

- (void)next {
    if (_storyIndex + 1 < _stories.count) {
        _storyIndex++;
        [self showStory];
    } else {
        [self nextPeer];
    }
}

- (void)previous {
    if (_storyIndex > 0) {
        _storyIndex--;
        [self showStory];
    } else if (_peerIndex > 0) {
        [self openPeer:_peerIndex - 1 fromEnd:true];
    } else {
        [self showStory];
    }
}

- (void)nextPeer {
    [self openPeer:_peerIndex + 1 fromEnd:false];
}

- (void)previousPeer {
    if (_peerIndex > 0) {
        [self openPeer:_peerIndex - 1 fromEnd:false];
    }
}

- (void)tapped:(UITapGestureRecognizer *)recognizer {
    CGPoint point = [recognizer locationInView:self.view];
    if (point.x < self.view.bounds.size.width * 0.3f) {
        [self previous];
    } else {
        [self next];
    }
}

- (void)held:(UILongPressGestureRecognizer *)recognizer {
    // hold to pause, like the modern app
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        [_timer invalidate];
        _timer = nil;
        [_player pause];
        if (_shownAt != nil) {
            _duration -= [[NSDate date] timeIntervalSinceDate:_shownAt];
        }
    } else if (recognizer.state == UIGestureRecognizerStateEnded || recognizer.state == UIGestureRecognizerStateCancelled) {
        if (_player == nil) {
            _shownAt = [NSDate date];
        }
        [_player play];
        [self startTimer];
    }
}

- (void)close {
    [_timer invalidate];
    _timer = nil;
    [_player stop];
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)startTimer {
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.05 target:self selector:@selector(tick) userInfo:nil repeats:true];
}

// --- one story

- (KXTLObject *)smallestVideoOf:(KXTLObject *)media {
    // the 3GS decodes H.264 up to 640x480 only: take the smallest quality the server offers
    KXTLObject *best = [media object:@"document"];
    int bestWidth = [[KXFiles videoAttributeOfDocument:best] int32:@"w"];
    for (KXTLObject *alt in [media array:@"alt_documents"]) {
        if (![[alt string:@"mime_type"] isEqualToString:@"video/mp4"]) {
            continue;
        }
        NSString *codec = [[KXFiles videoAttributeOfDocument:alt] string:@"video_codec"];
        if (codec.length > 0 && ![codec hasPrefix:@"h264"] && ![codec hasPrefix:@"avc"]) {
            continue;
        }
        int width = [[KXFiles videoAttributeOfDocument:alt] int32:@"w"];
        if (width > 0 && (bestWidth == 0 || width < bestWidth)) {
            best = alt;
            bestWidth = width;
        }
    }
    return best;
}

- (void)showStory {
    [_timer invalidate];
    _timer = nil;
    _shownAt = nil;
    [_player stop];
    [_player.view removeFromSuperview];
    _player = nil;
    [_spinner stopAnimating];
    if (_storyIndex >= _stories.count) {
        return;
    }
    KXTLObject *story = _stories[_storyIndex];
    NSString *peer = _peers[_peerIndex];
    [[KXStories shared] markReadPeer:peer maxId:[story int32:@"id"]];
    int32_t date = [story int32:@"date"];
    _dateLabel.text = date > 0 ? [KXPeers shortDateString:date] : @"";
    _captionLabel.text = [story string:@"caption"];
    [self updateProgress];
    [self.view setNeedsLayout];
    NSUInteger token = ++_loadToken;
    KXTLObject *media = [story object:@"media"];
    if ([media is:@"messageMediaPhoto"]) {
        KXTLObject *photo = [media object:@"photo"];
        _imageView.image = [KXFiles strippedThumbnailOfPhoto:photo];
        KXTLObject *size = [KXFiles bestSizeOfPhoto:photo maxSide:1280];
        if (size == nil) {
            [self beginWithDuration:5.0];
            return;
        }
        [_spinner startAnimating];
        [[KXFiles shared] imageForKey:[KXFiles keyForPhoto:photo size:size] location:[KXFiles locationForPhoto:photo size:size] datacenterId:[photo int32:@"dc_id"] completion:^(UIImage *image) {
            if (token != self->_loadToken) {
                return;
            }
            [self->_spinner stopAnimating];
            if (image != nil) {
                self->_imageView.image = image;
            }
            [self beginWithDuration:5.0];
        }];
    } else if ([media is:@"messageMediaDocument"]) {
        KXTLObject *document = [self smallestVideoOf:media];
        _imageView.image = [KXFiles strippedThumbnailOfDocument:document];
        NSString *thumbKey = nil;
        KXTLObject *thumbLocation = [KXFiles thumbnailLocationOfDocument:document key:&thumbKey maxSide:800];
        if (thumbLocation != nil) {
            [[KXFiles shared] imageForKey:thumbKey location:thumbLocation datacenterId:[document int32:@"dc_id"] completion:^(UIImage *image) {
                if (token == self->_loadToken && image != nil && self->_player == nil) {
                    self->_imageView.image = image;
                }
            }];
        }
        [_spinner startAnimating];
        [[KXFiles shared] fileForDocument:document completion:^(NSString *path) {
            if (token != self->_loadToken) {
                return;
            }
            [self->_spinner stopAnimating];
            if (path == nil) {
                [self beginWithDuration:3.0];
                return;
            }
            [self playVideoAtPath:path];
        }];
    } else {
        _imageView.image = nil;
        _captionLabel.text = @"Эту историю kx7 для iOS 6 показать не может.";
        [self.view setNeedsLayout];
        [self beginWithDuration:3.0];
    }
}

- (void)beginWithDuration:(NSTimeInterval)duration {
    _duration = duration;
    _shownAt = [NSDate date];
    [self startTimer];
}

- (void)playVideoAtPath:(NSString *)path {
    _player = [[MPMoviePlayerController alloc] initWithContentURL:[NSURL fileURLWithPath:path]];
    _player.controlStyle = MPMovieControlStyleNone;
    _player.scalingMode = MPMovieScalingModeAspectFill;
    _player.shouldAutoplay = true;
    _player.view.frame = self.view.bounds;
    _player.view.userInteractionEnabled = false;
    _player.view.backgroundColor = [UIColor clearColor];
    [self.view insertSubview:_player.view aboveSubview:_imageView];
    [_player prepareToPlay];
    [_player play];
    _shownAt = nil;
    [self startTimer];
}

- (void)playerStateChanged:(NSNotification *)notification {
    if (notification.object == _player && (_player.loadState & MPMovieLoadStatePlayable)) {
        _player.view.backgroundColor = [UIColor blackColor];
    }
}

- (void)playerFinished:(NSNotification *)notification {
    if (notification.object != _player || _player == nil) {
        return;
    }
    NSInteger reason = [notification.userInfo[MPMoviePlayerPlaybackDidFinishReasonUserInfoKey] integerValue];
    if (reason == MPMovieFinishReasonPlaybackError) {
        // a format this device cannot decode: leave the cover for a moment
        [_player.view removeFromSuperview];
        _player = nil;
        _captionLabel.text = @"Это видео не воспроизводится на этом устройстве.";
        [self.view setNeedsLayout];
        [self beginWithDuration:3.0];
        return;
    }
    [self next];
}

@end
