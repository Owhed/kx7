#import "KXMediaViewer.h"

#import <MediaPlayer/MediaPlayer.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXFiles.h"

// --- photo viewer

@interface KXPhotoViewController : UIViewController <UIScrollViewDelegate>
- (instancetype)initWithImage:(UIImage *)image;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation KXPhotoViewController {
    UIScrollView *_scrollView;
    UIImageView *_imageView;
    bool _statusBarWasHidden;
}

- (instancetype)initWithImage:(UIImage *)image {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _image = image;
        self.wantsFullScreenLayout = true;
    }
    return self;
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    view.backgroundColor = [UIColor blackColor];
    self.view = view;
    _scrollView = [[UIScrollView alloc] initWithFrame:view.bounds];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.delegate = self;
    _scrollView.showsHorizontalScrollIndicator = false;
    _scrollView.showsVerticalScrollIndicator = false;
    _scrollView.maximumZoomScale = 3.0f;
    [view addSubview:_scrollView];
    _imageView = [[UIImageView alloc] initWithImage:_image];
    _imageView.contentMode = UIViewContentModeScaleAspectFit;
    [_scrollView addSubview:_imageView];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    _spinner.center = CGPointMake(view.bounds.size.width / 2, view.bounds.size.height / 2);
    _spinner.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin | UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _spinner.hidesWhenStopped = true;
    [view addSubview:_spinner];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapped:)];
    doubleTap.numberOfTapsRequired = 2;
    [view addGestureRecognizer:doubleTap];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)];
    [tap requireGestureRecognizerToFail:doubleTap];
    [view addGestureRecognizer:tap];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
    [view addGestureRecognizer:press];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _statusBarWasHidden = [UIApplication sharedApplication].statusBarHidden;
    [[UIApplication sharedApplication] setStatusBarHidden:true withAnimation:UIStatusBarAnimationFade];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [[UIApplication sharedApplication] setStatusBarHidden:_statusBarWasHidden withAnimation:UIStatusBarAnimationFade];
}

- (void)setImage:(UIImage *)image {
    _image = image;
    _imageView.image = image;
    [self layoutImage];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutImage];
}

- (void)layoutImage {
    CGSize bounds = _scrollView.bounds.size;
    CGSize size = _image.size;
    if (size.width <= 0 || size.height <= 0) {
        return;
    }
    _scrollView.zoomScale = 1.0f;
    CGFloat scale = MIN(bounds.width / size.width, bounds.height / size.height);
    CGSize fitted = CGSizeMake(floorf((float)(size.width * scale)), floorf((float)(size.height * scale)));
    _imageView.frame = CGRectMake(0, 0, fitted.width, fitted.height);
    _scrollView.contentSize = fitted;
    [self centerImage];
}

- (void)centerImage {
    CGSize bounds = _scrollView.bounds.size;
    CGRect frame = _imageView.frame;
    frame.origin.x = frame.size.width < bounds.width ? floorf((float)(bounds.width - frame.size.width) / 2) : 0;
    frame.origin.y = frame.size.height < bounds.height ? floorf((float)(bounds.height - frame.size.height) / 2) : 0;
    _imageView.frame = frame;
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)__unused scrollView {
    return _imageView;
}

- (void)scrollViewDidZoom:(UIScrollView *)__unused scrollView {
    [self centerImage];
}

- (void)doubleTapped:(UITapGestureRecognizer *)recognizer {
    if (_scrollView.zoomScale > 1.01f) {
        [_scrollView setZoomScale:1.0f animated:true];
    } else {
        CGPoint point = [recognizer locationInView:_imageView];
        CGSize bounds = _scrollView.bounds.size;
        [_scrollView zoomToRect:CGRectMake(point.x - bounds.width / 6, point.y - bounds.height / 6, bounds.width / 3, bounds.height / 3) animated:true];
    }
}

- (void)pressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan && _image != nil) {
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:nil delegate:(id<UIActionSheetDelegate>)self cancelButtonTitle:@"Отмена" destructiveButtonTitle:nil otherButtonTitles:@"Сохранить фото", nil];
        [sheet showInView:self.view];
    }
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex != actionSheet.cancelButtonIndex && _image != nil) {
        UIImageWriteToSavedPhotosAlbum(_image, nil, NULL, NULL);
    }
}

- (void)close {
    [self dismissViewControllerAnimated:true completion:nil];
}

@end

// --- documents

@interface KXDocumentPresenter : NSObject <UIDocumentInteractionControllerDelegate>
@property (nonatomic, strong) UIDocumentInteractionController *interaction;
@property (nonatomic, weak) UIViewController *controller;
@end

@implementation KXDocumentPresenter

- (UIViewController *)documentInteractionControllerViewControllerForPreview:(UIDocumentInteractionController *)__unused controller {
    return self.controller.navigationController ?: self.controller;
}

@end

static KXDocumentPresenter *KXCurrentPresenter = nil;

@implementation KXMediaViewer

+ (UIImage *)playIcon {
    static UIImage *icon = nil;
    if (icon == nil) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(48, 48), false, 0.0f);
        [[UIColor colorWithWhite:0 alpha:0.5f] setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, 48, 48)] fill];
        [[UIColor whiteColor] setFill];
        UIBezierPath *triangle = [UIBezierPath bezierPath];
        [triangle moveToPoint:CGPointMake(19, 14)];
        [triangle addLineToPoint:CGPointMake(35, 24)];
        [triangle addLineToPoint:CGPointMake(19, 34)];
        [triangle closePath];
        [triangle fill];
        icon = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    }
    return icon;
}

+ (void)showImage:(UIImage *)image from:(UIViewController *)controller {
    if (image == nil) {
        return;
    }
    KXPhotoViewController *viewer = [[KXPhotoViewController alloc] initWithImage:image];
    viewer.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [controller presentViewController:viewer animated:true completion:nil];
}

+ (void)showPhoto:(KXTLObject *)photo thumbnail:(UIImage *)thumbnail from:(UIViewController *)controller {
    KXPhotoViewController *viewer = [[KXPhotoViewController alloc] initWithImage:thumbnail];
    viewer.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [controller presentViewController:viewer animated:true completion:nil];
    KXTLObject *size = [KXFiles bestSizeOfPhoto:photo maxSide:1280];
    if (size == nil) {
        return;
    }
    NSString *key = [KXFiles keyForPhoto:photo size:size];
    UIImage *ready = [[KXFiles shared] memoryImageForKey:key];
    if (ready != nil) {
        viewer.image = ready;
        return;
    }
    [viewer.view setNeedsLayout];
    [viewer.spinner startAnimating];
    __weak KXPhotoViewController *weakViewer = viewer;
    [[KXFiles shared] imageForKey:key location:[KXFiles locationForPhoto:photo size:size] datacenterId:[photo int32:@"dc_id"] completion:^(UIImage *image) {
        KXPhotoViewController *strongViewer = weakViewer;
        [strongViewer.spinner stopAnimating];
        if (image != nil) {
            strongViewer.image = image;
        }
    }];
}

+ (void)savePhoto:(KXTLObject *)photo {
    KXTLObject *size = [KXFiles bestSizeOfPhoto:photo maxSide:1280];
    if (size == nil) {
        return;
    }
    [[KXFiles shared] imageForKey:[KXFiles keyForPhoto:photo size:size] location:[KXFiles locationForPhoto:photo size:size] datacenterId:[photo int32:@"dc_id"] completion:^(UIImage *image) {
        if (image != nil) {
            UIImageWriteToSavedPhotosAlbum(image, nil, NULL, NULL);
        }
    }];
}

+ (void)openDocument:(KXTLObject *)document from:(UIViewController *)controller completion:(void (^)(void))completion {
    NSString *key = [KXFiles keyForDocument:document];
    NSInteger dc = [document int32:@"dc_id"];
    __weak UIViewController *weakController = controller;
    [[KXFiles shared] downloadLocation:[KXFiles locationForDocument:document] datacenterId:dc key:key progress:nil completion:^(NSData *data) {
        if (completion != nil) {
            completion();
        }
        UIViewController *strongController = weakController;
        if (data == nil || strongController == nil) {
            if (data == nil) {
                [KXTheme showAlertWithTitle:nil message:@"Не удалось скачать файл."];
            }
            return;
        }
        // the system viewers need the real file name and extension
        NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"open_%lld", [document int64:@"id"]]];
        [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:true attributes:nil error:nil];
        NSString *path = [directory stringByAppendingPathComponent:[KXFiles fileNameOfDocument:document]];
        if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            [data writeToFile:path atomically:true];
        }
        NSURL *url = [NSURL fileURLWithPath:path];
        NSString *mime = [document string:@"mime_type"] ?: @"";
        if ([mime hasPrefix:@"video/"] || [mime isEqualToString:@"audio/mpeg"] || [mime isEqualToString:@"audio/mp4"] || [mime isEqualToString:@"audio/x-m4a"]) {
            MPMoviePlayerViewController *player = [[MPMoviePlayerViewController alloc] initWithContentURL:url];
            [strongController presentMoviePlayerViewControllerAnimated:player];
            return;
        }
        KXDocumentPresenter *presenter = [[KXDocumentPresenter alloc] init];
        presenter.controller = strongController;
        presenter.interaction = [UIDocumentInteractionController interactionControllerWithURL:url];
        presenter.interaction.delegate = presenter;
        KXCurrentPresenter = presenter;
        if (![presenter.interaction presentPreviewAnimated:true]) {
            if (![presenter.interaction presentOpenInMenuFromRect:strongController.view.bounds inView:strongController.view animated:true]) {
                [KXTheme showAlertWithTitle:nil message:@"На этом устройстве нет приложения, которое откроет этот файл."];
            }
        }
    }];
}

@end
