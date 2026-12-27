#import "KXRoundRecorder.h"

#import <AVFoundation/AVFoundation.h>
#import "KXTheme.h"
#import "KXAccount.h"

static const int KXRoundSide = 320;
static const NSTimeInterval KXRoundMaxDuration = 60.0;

@interface KXRoundRecorderController () <AVCaptureFileOutputRecordingDelegate>
@end

@implementation KXRoundRecorderController {
    NSString *_peer;
    AVCaptureSession *_session;
    AVCaptureMovieFileOutput *_output;
    AVCaptureVideoPreviewLayer *_previewLayer;
    UIView *_previewContainer;
    CAShapeLayer *_progressLayer;
    UIButton *_recordButton;
    UIButton *_cancelButton;
    UILabel *_timeLabel;
    UILabel *_hintLabel;
    UIActivityIndicatorView *_spinner;
    NSTimer *_timer;
    NSDate *_startedAt;
    bool _cancelled;
    NSURL *_rawURL;
}

+ (bool)isAvailable {
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo] != nil;
}

- (instancetype)initWithPeer:(NSString *)peer {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _peer = peer;
        self.wantsFullScreenLayout = true;
        self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    }
    return self;
}

- (void)dealloc {
    [_timer invalidate];
    [_session stopRunning];
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor colorWithWhite:0.08f alpha:1.0f];
    self.view = view;
    _previewContainer = [[UIView alloc] init];
    _previewContainer.backgroundColor = [UIColor blackColor];
    _previewContainer.clipsToBounds = true;
    [view addSubview:_previewContainer];
    _progressLayer = [CAShapeLayer layer];
    _progressLayer.fillColor = [[UIColor clearColor] CGColor];
    _progressLayer.strokeColor = [[KXTheme accentColor] CGColor];
    _progressLayer.lineWidth = 4;
    _progressLayer.strokeEnd = 0;
    [view.layer addSublayer:_progressLayer];
    _timeLabel = [[UILabel alloc] init];
    _timeLabel.font = [UIFont boldSystemFontOfSize:17];
    _timeLabel.textColor = [UIColor whiteColor];
    _timeLabel.backgroundColor = [UIColor clearColor];
    _timeLabel.textAlignment = NSTextAlignmentCenter;
    _timeLabel.text = @"0:00";
    [view addSubview:_timeLabel];
    _hintLabel = [[UILabel alloc] init];
    _hintLabel.font = [UIFont systemFontOfSize:14];
    _hintLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7f];
    _hintLabel.backgroundColor = [UIColor clearColor];
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.text = @"Нажмите, чтобы начать запись";
    [view addSubview:_hintLabel];
    _recordButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_recordButton setImage:[self recordImage:false] forState:UIControlStateNormal];
    [_recordButton addTarget:self action:@selector(recordTapped) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_recordButton];
    _cancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_cancelButton setTitle:@"Отмена" forState:UIControlStateNormal];
    [_cancelButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [_cancelButton addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_cancelButton];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _spinner.hidesWhenStopped = true;
    [view addSubview:_spinner];
}

- (UIImage *)recordImage:(bool)recording {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(72, 72), false, 0.0f);
    [[UIColor whiteColor] setStroke];
    UIBezierPath *ring = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(3, 3, 66, 66)];
    ring.lineWidth = 4;
    [ring stroke];
    [KXRGB(0xff3b30) setFill];
    if (recording) {
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(24, 24, 24, 24) cornerRadius:4] fill];
    } else {
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(10, 10, 52, 52)] fill];
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGSize size = self.view.bounds.size;
    CGFloat side = MIN(size.width - 60, 260);
    CGRect circle = CGRectMake(floorf((float)(size.width - side) / 2), 70, side, side);
    _previewContainer.frame = circle;
    _previewContainer.layer.cornerRadius = side / 2;
    _previewLayer.frame = _previewContainer.bounds;
    _progressLayer.frame = CGRectInset(circle, -6, -6);
    UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(side / 2 + 6, side / 2 + 6) radius:side / 2 + 4 startAngle:(CGFloat)-M_PI_2 endAngle:(CGFloat)(M_PI * 1.5) clockwise:true];
    _progressLayer.path = path.CGPath;
    _timeLabel.frame = CGRectMake(0, CGRectGetMaxY(circle) + 18, size.width, 22);
    _hintLabel.frame = CGRectMake(0, CGRectGetMaxY(circle) + 42, size.width, 20);
    _recordButton.frame = CGRectMake(floorf((float)(size.width - 72) / 2), size.height - 110, 72, 72);
    _cancelButton.frame = CGRectMake(10, size.height - 92, 90, 36);
    _spinner.center = CGPointMake(CGRectGetMidX(circle), CGRectGetMidY(circle));
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:true withAnimation:UIStatusBarAnimationFade];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_session == nil) {
        [self startSession];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:false withAnimation:UIStatusBarAnimationFade];
}

- (AVCaptureDevice *)camera {
    for (AVCaptureDevice *device in [AVCaptureDevice devicesWithMediaType:AVMediaTypeVideo]) {
        if (device.position == AVCaptureDevicePositionFront) {
            return device;
        }
    }
    return [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];
}

- (void)startSession {
    _session = [[AVCaptureSession alloc] init];
    if ([_session canSetSessionPreset:AVCaptureSessionPreset640x480]) {
        _session.sessionPreset = AVCaptureSessionPreset640x480;
    } else {
        _session.sessionPreset = AVCaptureSessionPresetMedium;
    }
    NSError *error = nil;
    AVCaptureDeviceInput *video = [AVCaptureDeviceInput deviceInputWithDevice:[self camera] error:&error];
    if (video == nil || ![_session canAddInput:video]) {
        [KXTheme showAlertWithTitle:nil message:@"Камера недоступна."];
        [self cancel];
        return;
    }
    [_session addInput:video];
    AVCaptureDevice *microphone = [AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeAudio];
    AVCaptureDeviceInput *audio = microphone != nil ? [AVCaptureDeviceInput deviceInputWithDevice:microphone error:nil] : nil;
    if (audio != nil && [_session canAddInput:audio]) {
        [_session addInput:audio];
    }
    _output = [[AVCaptureMovieFileOutput alloc] init];
    _output.maxRecordedDuration = CMTimeMakeWithSeconds(KXRoundMaxDuration, 600);
    if ([_session canAddOutput:_output]) {
        [_session addOutput:_output];
    }
    AVCaptureConnection *connection = [_output connectionWithMediaType:AVMediaTypeVideo];
    if (connection.isVideoOrientationSupported) {
        connection.videoOrientation = AVCaptureVideoOrientationPortrait;
    }
    _previewLayer = [AVCaptureVideoPreviewLayer layerWithSession:_session];
    _previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
    _previewLayer.frame = _previewContainer.bounds;
    [_previewContainer.layer addSublayer:_previewLayer];
    [_session startRunning];
}

- (void)recordTapped {
    if (_output.isRecording) {
        [_output stopRecording];
        return;
    }
    if (_output == nil) {
        return;
    }
    _rawURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"kx7-round-raw.mov"]];
    [[NSFileManager defaultManager] removeItemAtURL:_rawURL error:nil];
    [_output startRecordingToOutputFileURL:_rawURL recordingDelegate:self];
    _startedAt = [NSDate date];
    [_recordButton setImage:[self recordImage:true] forState:UIControlStateNormal];
    _hintLabel.text = @"Нажмите ещё раз, чтобы отправить";
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(tick) userInfo:nil repeats:true];
}

- (void)tick {
    NSTimeInterval elapsed = [[NSDate date] timeIntervalSinceDate:_startedAt];
    _timeLabel.text = [NSString stringWithFormat:@"%d:%02d", (int)elapsed / 60, (int)elapsed % 60];
    _progressLayer.strokeEnd = (CGFloat)MIN(1.0, elapsed / KXRoundMaxDuration);
}

- (void)cancel {
    _cancelled = true;
    [_timer invalidate];
    if (_output.isRecording) {
        [_output stopRecording];
    }
    [_session stopRunning];
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)captureOutput:(AVCaptureFileOutput *)__unused output didFinishRecordingToOutputFileAtURL:(NSURL *)fileURL fromConnections:(NSArray *)__unused connections error:(NSError *)error {
    [_timer invalidate];
    _timer = nil;
    if (_cancelled) {
        [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];
        return;
    }
    // reaching the 60 s limit also ends here, with an error that still leaves a good file
    bool finished = error == nil || [error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] boolValue];
    if (!finished) {
        [KXTheme showAlertWithTitle:nil message:@"Не удалось записать видео."];
        [self cancel];
        return;
    }
    [_session stopRunning];
    _recordButton.enabled = false;
    _cancelButton.enabled = false;
    _hintLabel.text = @"Готовлю видео…";
    [_spinner startAnimating];
    [self exportSquare:fileURL];
}

- (void)exportSquare:(NSURL *)rawURL {
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:rawURL options:nil];
    AVAssetTrack *track = [[asset tracksWithMediaType:AVMediaTypeVideo] firstObject];
    if (track == nil) {
        [self cancel];
        return;
    }
    // turn upright, cut the middle square, scale to KXRoundSide
    CGAffineTransform t = track.preferredTransform;
    CGRect shown = CGRectApplyAffineTransform(CGRectMake(0, 0, track.naturalSize.width, track.naturalSize.height), t);
    CGFloat w = fabs(shown.size.width), h = fabs(shown.size.height), side = MIN(w, h);
    CGAffineTransform move = CGAffineTransformMakeTranslation(-shown.origin.x - (w - side) / 2, -shown.origin.y - (h - side) / 2);
    CGAffineTransform scale = CGAffineTransformMakeScale(KXRoundSide / side, KXRoundSide / side);
    CGAffineTransform transform = CGAffineTransformConcat(CGAffineTransformConcat(t, move), scale);
    AVMutableVideoCompositionLayerInstruction *layer = [AVMutableVideoCompositionLayerInstruction videoCompositionLayerInstructionWithAssetTrack:track];
    [layer setTransform:transform atTime:kCMTimeZero];
    AVMutableVideoCompositionInstruction *instruction = [AVMutableVideoCompositionInstruction videoCompositionInstruction];
    instruction.timeRange = CMTimeRangeMake(kCMTimeZero, asset.duration);
    instruction.layerInstructions = @[layer];
    AVMutableVideoComposition *composition = [AVMutableVideoComposition videoComposition];
    composition.renderSize = CGSizeMake(KXRoundSide, KXRoundSide);
    composition.frameDuration = CMTimeMake(1, 30);
    composition.instructions = @[instruction];
    AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:asset presetName:AVAssetExportPresetMediumQuality];
    NSURL *outURL = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"kx7-round.mp4"]];
    [[NSFileManager defaultManager] removeItemAtURL:outURL error:nil];
    export.outputURL = outURL;
    export.outputFileType = AVFileTypeMPEG4;
    export.videoComposition = composition;
    export.shouldOptimizeForNetworkUse = true;
    int duration = MAX(1, (int)lround(CMTimeGetSeconds(asset.duration)));
    NSString *peer = _peer;
    [export exportAsynchronouslyWithCompletionHandler:^{
        bool ok = export.status == AVAssetExportSessionStatusCompleted;
        NSData *data = ok ? [NSData dataWithContentsOfURL:outURL] : nil;
        NSData *thumbnail = nil;
        if (data != nil) {
            AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:[AVURLAsset URLAssetWithURL:outURL options:nil]];
            CGImageRef image = [generator copyCGImageAtTime:kCMTimeZero actualTime:NULL error:nil];
            if (image != NULL) {
                thumbnail = UIImageJPEGRepresentation([UIImage imageWithCGImage:image], 0.7f);
                CGImageRelease(image);
            }
        }
        [[NSFileManager defaultManager] removeItemAtURL:rawURL error:nil];
        [[NSFileManager defaultManager] removeItemAtURL:outURL error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_spinner stopAnimating];
            if (data == nil) {
                NSLog(@"[kx7] round export failed: %@", export.error);
                [KXTheme showAlertWithTitle:nil message:@"Не удалось подготовить видео."];
            } else {
                [[KXAccount shared] sendRoundVideoData:data thumbnail:thumbnail duration:duration side:KXRoundSide toPeer:peer];
            }
            [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
        });
    }];
}

@end
