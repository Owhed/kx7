#import "KXChatController.h"

#import <MtProtoKit/MTRpcError.h>
#import "KXTheme.h"
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"
#import "KXFiles.h"
#import "KXLottie.h"
#import "KXVoice.h"
#import "KXAccount.h"
#import "KXMediaViewer.h"
#import "KXProfileController.h"
#import "KXRoundRecorder.h"
#import <AVFoundation/AVFoundation.h>

typedef NS_ENUM(NSInteger, KXItemKind) {
    KXItemKindText,
    KXItemKindPhoto,
    KXItemKindVideo,
    KXItemKindRound,
    KXItemKindDocument,
    KXItemKindSticker,
    KXItemKindService,
    KXItemKindDate
};

static const CGFloat KXBubbleTail = 6;
static const CGFloat KXTextFontSize = 16;
// How much of a chat is in memory: a phone with 256 MB cannot hold a long one whole. Past the limit the far end is let go
static const int KXFirstMessages = 40;
static const int KXMaxMessages = 400;
static const int KXWindowStep = 200;

// What a row shows and where, computed once per width
@interface KXChatItem : NSObject
@property (nonatomic) KXItemKind kind;
@property (nonatomic, strong) KXTLObject *message;
@property (nonatomic) bool outgoing;
@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSString *senderName;
@property (nonatomic, strong) NSString *replyName;
@property (nonatomic, strong) NSString *replyText;
@property (nonatomic, strong) NSString *forwardName;
@property (nonatomic, strong) NSString *time;
@property (nonatomic, strong) KXTLObject *photo;
@property (nonatomic, strong) KXTLObject *document;
@property (nonatomic, strong) NSString *documentTitle;
@property (nonatomic, strong) NSString *documentSubtitle;
@property (nonatomic) CGSize mediaSize;
@property (nonatomic) bool voice;
@property (nonatomic, strong) NSData *waveform;
@property (nonatomic) int duration;
// layout
@property (nonatomic) CGFloat layoutWidth;
@property (nonatomic) CGFloat height;
@property (nonatomic) CGRect bubbleFrame;
@property (nonatomic) CGRect nameFrame;
@property (nonatomic) CGRect forwardFrame;
@property (nonatomic) CGRect replyFrame;
@property (nonatomic) CGRect mediaFrame;
@property (nonatomic) CGRect textFrame;
@property (nonatomic) CGRect timeFrame;
@end

@implementation KXChatItem
@end

static UIFont *KXTextFont(void) { return [UIFont systemFontOfSize:KXTextFontSize]; }
static UIFont *KXSmallFont(void) { return [UIFont systemFontOfSize:12]; }
static UIFont *KXNameFont(void) { return [UIFont boldSystemFontOfSize:14]; }

static NSString *KXDurationString(int seconds) {
    return [NSString stringWithFormat:@"%d:%02d", seconds / 60, seconds % 60];
}

static UIColor *KXColorForName(NSString *name) {
    NSArray *colors = @[KXRGB(0xd54c3f), KXRGB(0xe0802b), KXRGB(0x8e5ec6), KXRGB(0x4ca64a), KXRGB(0x3e9fb6), KXRGB(0x3d7fd2), KXRGB(0xd34f8c)];
    NSUInteger hash = 0;
    for (NSUInteger i = 0; i < name.length; i++) {
        hash = hash * 31 + [name characterAtIndex:i];
    }
    return colors[hash % colors.count];
}

@interface KXMessageCell : UITableViewCell
@property (nonatomic, strong) KXChatItem *item;
@property (nonatomic, strong) UIImageView *bubbleView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *forwardLabel;
@property (nonatomic, strong) UIView *replyBar;
@property (nonatomic, strong) UILabel *replyNameLabel;
@property (nonatomic, strong) UILabel *replyTextLabel;
@property (nonatomic, strong) UIImageView *mediaView;
@property (nonatomic, strong) UIImageView *playView;
@property (nonatomic, strong) UIView *documentIcon;
@property (nonatomic, strong) UILabel *documentTitleLabel;
@property (nonatomic, strong) UILabel *documentSubtitleLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *textView;
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, strong) UIImageView *stateView;
@property (nonatomic, strong) UILabel *serviceLabel;
@property (nonatomic, strong) UIImageView *serviceBackground;
@property (nonatomic, strong) CALayer *roundLayer; // the playing round video
@property (nonatomic, strong) KXLottieView *lottieView; // animated sticker
@property (nonatomic, strong) UIImageView *voiceGlyph;
@property (nonatomic, strong) KXWaveformView *waveformView;
- (void)updateVoice;
@end

@implementation KXMessageCell

- (UILabel *)label:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *label = [[UILabel alloc] init];
    label.font = font;
    label.textColor = color;
    label.backgroundColor = [UIColor clearColor];
    label.numberOfLines = lines;
    [self.contentView addSubview:label];
    return label;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (self != nil) {
        self.backgroundColor = [UIColor clearColor];
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        UIColor *service = [UIColor colorWithRed:0.42f green:0.53f blue:0.62f alpha:0.55f];
        _serviceBackground = [[UIImageView alloc] initWithImage:[KXTheme badgeImageWithColor:service]];
        [self.contentView addSubview:_serviceBackground];
        _serviceLabel = [self label:[UIFont boldSystemFontOfSize:13] color:[UIColor whiteColor] lines:0];
        _serviceLabel.textAlignment = NSTextAlignmentCenter;
        _bubbleView = [[UIImageView alloc] init];
        [self.contentView addSubview:_bubbleView];
        _nameLabel = [self label:KXNameFont() color:[KXTheme accentColor] lines:1];
        _forwardLabel = [self label:[UIFont systemFontOfSize:13] color:[KXTheme accentColor] lines:1];
        _replyBar = [[UIView alloc] init];
        [self.contentView addSubview:_replyBar];
        _replyNameLabel = [self label:[UIFont boldSystemFontOfSize:13] color:[KXTheme accentColor] lines:1];
        _replyTextLabel = [self label:[UIFont systemFontOfSize:13] color:[UIColor blackColor] lines:1];
        _mediaView = [[UIImageView alloc] init];
        _mediaView.contentMode = UIViewContentModeScaleAspectFill;
        _mediaView.clipsToBounds = true;
        _mediaView.layer.cornerRadius = 10;
        [self.contentView addSubview:_mediaView];
        _lottieView = [[KXLottieView alloc] init];
        _lottieView.hidden = true;
        _lottieView.userInteractionEnabled = false;
        [self.contentView addSubview:_lottieView];
        _playView = [[UIImageView alloc] initWithImage:[KXMediaViewer playIcon]];
        [self.contentView addSubview:_playView];
        _documentIcon = [[UIView alloc] init];
        _documentIcon.layer.cornerRadius = 22;
        [self.contentView addSubview:_documentIcon];
        _voiceGlyph = [[UIImageView alloc] initWithFrame:CGRectMake(12, 12, 20, 20)];
        [_documentIcon addSubview:_voiceGlyph];
        _waveformView = [[KXWaveformView alloc] init];
        [self.contentView addSubview:_waveformView];
        _documentTitleLabel = [self label:[UIFont boldSystemFontOfSize:15] color:[UIColor blackColor] lines:1];
        _documentTitleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        _documentSubtitleLabel = [self label:[UIFont systemFontOfSize:13] color:[KXTheme secondaryTextColor] lines:1];
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhite];
        _spinner.hidesWhenStopped = true;
        [self.contentView addSubview:_spinner];
        _textView = [self label:KXTextFont() color:[UIColor blackColor] lines:0];
        _timeLabel = [self label:KXSmallFont() color:[KXTheme secondaryTextColor] lines:1];
        _timeLabel.textAlignment = NSTextAlignmentRight;
        _stateView = [[UIImageView alloc] init];
        [self.contentView addSubview:_stateView];
    }
    return self;
}

- (void)setItem:(KXChatItem *)item {
    _item = item;
    bool service = item.kind == KXItemKindService || item.kind == KXItemKindDate;
    bool sticker = item.kind == KXItemKindSticker;
    _serviceBackground.hidden = !service;
    _serviceLabel.hidden = !service;
    _bubbleView.hidden = service || sticker;
    _serviceLabel.text = service ? item.text : nil;
    if (service) {
        for (UIView *view in @[_nameLabel, _forwardLabel, _replyBar, _replyNameLabel, _replyTextLabel, _mediaView, _playView, _documentIcon, _documentTitleLabel, _documentSubtitleLabel, _textView, _timeLabel, _stateView]) {
            view.hidden = true;
        }
        [_spinner stopAnimating];
        [self setNeedsLayout];
        return;
    }
    _bubbleView.image = [KXTheme bubbleImageOutgoing:item.outgoing];
    UIColor *secondary = item.outgoing ? [KXTheme outgoingSecondaryColor] : [KXTheme secondaryTextColor];
    _nameLabel.hidden = item.senderName == nil;
    _nameLabel.text = item.senderName;
    _nameLabel.textColor = KXColorForName(item.senderName);
    _forwardLabel.hidden = item.forwardName == nil;
    _forwardLabel.text = item.forwardName != nil ? [@"Переслано от " stringByAppendingString:item.forwardName] : nil;
    _forwardLabel.textColor = item.outgoing ? [KXTheme outgoingSecondaryColor] : [KXTheme accentColor];
    bool reply = item.replyName != nil;
    _replyBar.hidden = !reply;
    _replyNameLabel.hidden = !reply;
    _replyTextLabel.hidden = !reply;
    _replyBar.backgroundColor = item.outgoing ? [KXTheme outgoingSecondaryColor] : [KXTheme accentColor];
    _replyNameLabel.textColor = _replyBar.backgroundColor;
    _replyNameLabel.text = item.replyName;
    _replyTextLabel.text = item.replyText;
    bool round = item.kind == KXItemKindRound;
    bool media = item.kind == KXItemKindPhoto || item.kind == KXItemKindVideo || round || sticker;
    _bubbleView.hidden = service || sticker || round;
    _mediaView.hidden = !media;
    _mediaView.layer.cornerRadius = sticker ? 0 : (round ? item.mediaFrame.size.width / 2 : 10);
    _playView.hidden = item.kind != KXItemKindVideo && !round;
    [self.roundLayer removeFromSuperlayer];
    self.roundLayer = nil;
    bool document = item.kind == KXItemKindDocument;
    _documentIcon.hidden = !document;
    _documentIcon.backgroundColor = item.outgoing ? [KXTheme outgoingSecondaryColor] : [KXTheme accentColor];
    _documentTitleLabel.hidden = !document || item.voice;
    _waveformView.hidden = !document || !item.voice;
    _voiceGlyph.hidden = !item.voice;
    _waveformView.waveform = item.waveform;
    _waveformView.color = item.outgoing ? [KXTheme outgoingSecondaryColor] : [UIColor colorWithWhite:0.75f alpha:1];
    _waveformView.playedColor = item.outgoing ? [UIColor colorWithRed:0.2f green:0.55f blue:0.2f alpha:1] : [KXTheme accentColor];
    _documentSubtitleLabel.hidden = !document;
    _documentTitleLabel.text = item.documentTitle;
    _documentSubtitleLabel.text = item.documentSubtitle;
    _documentSubtitleLabel.textColor = secondary;
    _textView.hidden = item.text.length == 0 || sticker;
    _textView.text = item.text;
    _textView.font = KXTextFont();
    _mediaView.contentMode = sticker ? UIViewContentModeScaleAspectFit : UIViewContentModeScaleAspectFill;
    _mediaView.clipsToBounds = !sticker;
    [_lottieView stop];
    _lottieView.animation = nil;
    _lottieView.hidden = true;
    _timeLabel.hidden = false;
    _timeLabel.text = item.time;
    _timeLabel.textColor = secondary;
    _stateView.hidden = !item.outgoing;
    KXAccount *account = [KXAccount shared];
    if ([account isPendingMessage:item.message]) {
        _stateView.image = [KXTheme clockImageWithColor:secondary];
    } else if ([account isFailedMessage:item.message]) {
        _stateView.image = nil;
        _timeLabel.text = [@"Не отправлено  " stringByAppendingString:item.time];
        _timeLabel.textColor = [UIColor redColor];
    } else {
        NSString *peer = KXPeerKeyFromPeer([item.message object:@"peer_id"]);
        KXDialog *dialog = [[KXStore shared] dialogForPeer:peer];
        bool read = dialog != nil && [item.message int32:@"id"] <= dialog.readOutboxMaxId;
        _stateView.image = [KXTheme checkmarkImageDouble:read color:secondary];
    }
    [self loadMedia];
    [self updateVoice];
    [self setNeedsLayout];
}

- (void)updateVoice {
    KXChatItem *item = _item;
    if (!item.voice) {
        return;
    }
    KXVoicePlayer *player = [KXVoicePlayer shared];
    bool current = player.documentId != 0 && player.documentId == [item.document int64:@"id"];
    bool playing = current && !player.loading && player.currentTime > 0;
    _voiceGlyph.image = [KXTheme voiceGlyphPlaying:current && !player.loading];
    if (current && player.loading) {
        [_spinner startAnimating];
        _voiceGlyph.hidden = true;
    } else {
        [_spinner stopAnimating];
        _voiceGlyph.hidden = false;
    }
    _waveformView.progress = playing && player.duration > 0 ? (float)(player.currentTime / player.duration) : 0;
    _documentSubtitleLabel.text = playing ? KXDurationString((int)player.currentTime) : item.documentSubtitle;
}

- (void)loadMedia {
    KXChatItem *item = _item;
    [_spinner stopAnimating];
    if (item.kind == KXItemKindPhoto || item.kind == KXItemKindVideo || item.kind == KXItemKindRound) {
        KXFiles *files = [KXFiles shared];
        KXTLObject *photo = item.photo;
        KXTLObject *size = item.kind == KXItemKindPhoto ? [KXFiles bestSizeOfPhoto:photo maxSide:800] : nil;
        NSString *key = nil;
        KXTLObject *location = nil;
        NSInteger dc = 0;
        if (item.kind == KXItemKindPhoto && size != nil) {
            key = [KXFiles keyForPhoto:photo size:size];
            location = [KXFiles locationForPhoto:photo size:size];
            dc = [photo int32:@"dc_id"];
        } else if (item.kind == KXItemKindVideo || item.kind == KXItemKindRound) {
            KXTLObject *thumb = [KXFiles bestSizeOfPhoto:item.document maxSide:400];
            for (KXTLObject *candidate in [item.document array:@"thumbs"]) {
                if ([candidate is:@"photoSize"] || [candidate is:@"photoSizeProgressive"]) {
                    thumb = candidate;
                }
            }
            if (thumb != nil) {
                key = [NSString stringWithFormat:@"docthumb_%lld_%@", [item.document int64:@"id"], [thumb string:@"type"]];
                location = [KXTLObject objectWithPredicate:@"inputDocumentFileLocation" fields:@{
                    @"id": item.document[@"id"] ?: @0, @"access_hash": item.document[@"access_hash"] ?: @0,
                    @"file_reference": item.document[@"file_reference"] ?: [NSData data], @"thumb_size": [thumb string:@"type"] ?: @""}];
                dc = [item.document int32:@"dc_id"];
            }
        }
        UIImage *ready = key != nil ? [files memoryImageForKey:key] : nil;
        if (ready != nil) {
            _mediaView.image = ready;
            return;
        }
        UIImage *stripped = nil;
        if (item.kind == KXItemKindPhoto) {
            stripped = [KXFiles strippedThumbnailOfPhoto:photo];
        } else {
            for (KXTLObject *thumb in [item.document array:@"thumbs"]) {
                if ([thumb is:@"photoStrippedSize"]) {
                    stripped = [KXFiles imageFromStrippedBytes:thumb[@"bytes"]];
                }
            }
        }
        _mediaView.image = stripped;
        _mediaView.backgroundColor = [UIColor colorWithWhite:0.85f alpha:1.0f];
        if (key != nil) {
            [_spinner startAnimating];
            __weak KXMessageCell *weakSelf = self;
            [files imageForKey:key location:location datacenterId:dc completion:^(UIImage *image) {
                KXMessageCell *cell = weakSelf;
                if (cell != nil && cell.item == item) {
                    [cell.spinner stopAnimating];
                    if (image != nil) {
                        cell.mediaView.image = image;
                    }
                }
            }];
        }
    } else if (item.kind == KXItemKindSticker) {
        [self loadSticker];
    } else if (item.kind == KXItemKindDocument) {
        if ([[KXFiles shared] isDownloadingKey:[KXFiles keyForDocument:item.document]]) {
            [_spinner startAnimating];
        }
    } else {
        _mediaView.image = nil;
    }
}

// Stickers: WebP pictures (libwebp), .tgs animations (KXLottie), video stickers (webm: iOS 6 has no VP9) as their picture
static NSCache *KXStickerCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [[NSCache alloc] init];
        cache.countLimit = 40;
    });
    return cache;
}

- (void)loadSticker {
    KXChatItem *item = _item;
    KXTLObject *document = item.document;
    NSString *mime = [document string:@"mime_type"];
    NSString *docKey = [KXFiles keyForDocument:document];
    bool animated = [mime isEqualToString:@"application/x-tgsticker"];
    bool picture = [mime isEqualToString:@"image/webp"] || [mime isEqualToString:@"image/png"];
    _mediaView.backgroundColor = [UIColor clearColor];
    id cached = docKey != nil ? [KXStickerCache() objectForKey:docKey] : nil;
    if (cached != nil) {
        [self showSticker:cached];
        return;
    }
    // the small picture first (or the only one for video stickers)
    NSString *thumbKey = nil;
    KXTLObject *thumbLocation = [KXFiles thumbnailLocationOfDocument:document key:&thumbKey maxSide:320];
    UIImage *thumb = thumbKey != nil ? [[KXFiles shared] memoryImageForKey:thumbKey] : nil;
    _mediaView.image = thumb ?: [KXFiles strippedThumbnailOfDocument:document];
    __weak KXMessageCell *weakSelf = self;
    if (thumb == nil && thumbLocation != nil && !picture) {
        [[KXFiles shared] imageForKey:thumbKey location:thumbLocation datacenterId:[document int32:@"dc_id"] completion:^(UIImage *image) {
            KXMessageCell *cell = weakSelf;
            if (cell != nil && cell.item == item && image != nil && cell.lottieView.animation == nil) {
                cell.mediaView.image = image;
            }
        }];
    }
    if (!animated && !picture) {
        return;
    }
    [[KXFiles shared] fileForDocument:document completion:^(NSString *path) {
        if (path == nil) {
            return;
        }
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
            NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
            id result = nil;
            if (data != nil) {
                result = animated ? [KXLottieAnimation animationWithTGSData:data] : (KXImageFromWebP(data) ?: [UIImage imageWithData:data]);
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                if (result == nil) {
                    return;
                }
                [KXStickerCache() setObject:result forKey:docKey];
                KXMessageCell *cell = weakSelf;
                if (cell != nil && cell.item == item) {
                    [cell showSticker:result];
                }
            });
        });
    }];
}

- (void)showSticker:(id)sticker {
    if ([sticker isKindOfClass:[KXLottieAnimation class]]) {
        _lottieView.hidden = false;
        _lottieView.loops = true;
        _lottieView.animation = sticker;
        [_lottieView play];
        _mediaView.image = nil;
    } else {
        _mediaView.image = sticker;
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window == nil) {
        [_lottieView stop]; // only stickers on screen use the CPU
    } else if (_lottieView.animation != nil) {
        [_lottieView play];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    KXChatItem *item = _item;
    if (item.kind == KXItemKindService || item.kind == KXItemKindDate) {
        CGRect text = item.textFrame;
        _serviceLabel.frame = text;
        _serviceBackground.frame = CGRectInset(text, -10, -3);
        return;
    }
    _bubbleView.frame = item.bubbleFrame;
    _nameLabel.frame = item.nameFrame;
    _forwardLabel.frame = item.forwardFrame;
    CGRect reply = item.replyFrame;
    _replyBar.frame = CGRectMake(reply.origin.x, reply.origin.y + 1, 2, reply.size.height - 2);
    _replyNameLabel.frame = CGRectMake(reply.origin.x + 8, reply.origin.y, reply.size.width - 8, 16);
    _replyTextLabel.frame = CGRectMake(reply.origin.x + 8, reply.origin.y + 16, reply.size.width - 8, 17);
    CGRect media = item.mediaFrame;
    if (item.kind == KXItemKindDocument) {
        _documentIcon.frame = CGRectMake(media.origin.x, media.origin.y, 44, 44);
        _documentTitleLabel.frame = CGRectMake(media.origin.x + 52, media.origin.y + 3, media.size.width - 52, 19);
        _waveformView.frame = CGRectMake(media.origin.x + 52, media.origin.y + 2, media.size.width - 52, 20);
        _documentSubtitleLabel.frame = CGRectMake(media.origin.x + 52, media.origin.y + 23, media.size.width - 52, 17);
        _spinner.center = CGPointMake(CGRectGetMidX(_documentIcon.frame), CGRectGetMidY(_documentIcon.frame));
    } else {
        _mediaView.frame = media;
        _playView.center = CGPointMake(CGRectGetMidX(media), CGRectGetMidY(media));
        _spinner.center = _playView.center;
    }
    _textView.frame = item.textFrame;
    _lottieView.frame = _mediaView.frame;
    self.roundLayer.frame = _mediaView.bounds;
    CGRect time = item.timeFrame;
    if (item.outgoing) {
        CGFloat stateWidth = 17;
        _timeLabel.frame = CGRectMake(time.origin.x - stateWidth - 60, time.origin.y, time.size.width + 60, time.size.height);
        _stateView.frame = CGRectMake(CGRectGetMaxX(time) - stateWidth + 2, time.origin.y + 3, _stateView.image.size.width, _stateView.image.size.height);
        _timeLabel.frame = CGRectMake(CGRectGetMaxX(time) - stateWidth - 2 - 120, time.origin.y, 120, time.size.height);
    } else {
        _timeLabel.frame = CGRectMake(CGRectGetMaxX(time) - 120, time.origin.y, 120, time.size.height);
    }
}

@end

// --- the input bar

@interface KXInputBar : UIView
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIButton *attachButton;
@property (nonatomic, strong) UIButton *sendButton;
@property (nonatomic, strong) UIButton *micButton;
@property (nonatomic, strong) UIView *recordingPanel;   // covers the field while a voice message records
@property (nonatomic, strong) UIView *recordingDot;
@property (nonatomic, strong) UILabel *recordingLabel;
@property (nonatomic, strong) UILabel *placeholder;
- (void)updateButtons;
@property (nonatomic, strong) UIView *replyPanel;
@property (nonatomic, strong) UILabel *replyNameLabel;
@property (nonatomic, strong) UILabel *replyTextLabel;
@property (nonatomic, strong) UIButton *replyCloseButton;
@property (nonatomic) bool showsReply;
- (CGFloat)preferredHeight;
@end

@implementation KXInputBar {
    UIView *_hairline;
    UIView *_field;
    UIView *_replyBar;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self != nil) {
        self.backgroundColor = KXRGB(0xf7f7f7);
        _hairline = [[UIView alloc] init];
        _hairline.backgroundColor = KXRGB(0xb2b2b2);
        [self addSubview:_hairline];
        _field = [[UIView alloc] init];
        _field.backgroundColor = [UIColor whiteColor];
        _field.layer.cornerRadius = 16;
        _field.layer.borderWidth = 1.0f / [UIScreen mainScreen].scale;
        _field.layer.borderColor = [KXRGB(0xc8c8cd) CGColor];
        [self addSubview:_field];
        _textView = [[UITextView alloc] init];
        _textView.font = KXTextFont();
        _textView.backgroundColor = [UIColor clearColor];
        _textView.scrollsToTop = false;
        [_field addSubview:_textView];
        _placeholder = [[UILabel alloc] init];
        _placeholder.text = @"Сообщение";
        _placeholder.font = KXTextFont();
        _placeholder.textColor = KXRGB(0xb8b8be);
        _placeholder.backgroundColor = [UIColor clearColor];
        [_field addSubview:_placeholder];
        _attachButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_attachButton setImage:[KXTheme attachIcon] forState:UIControlStateNormal];
        [self addSubview:_attachButton];
        _sendButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_sendButton setImage:[KXTheme sendIcon] forState:UIControlStateNormal];
        [self addSubview:_sendButton];
        _micButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_micButton setImage:[KXTheme micIcon] forState:UIControlStateNormal];
        [self addSubview:_micButton];
        _recordingPanel = [[UIView alloc] init];
        _recordingPanel.backgroundColor = self.backgroundColor;
        _recordingPanel.hidden = true;
        [self addSubview:_recordingPanel];
        _recordingDot = [[UIView alloc] initWithFrame:CGRectMake(16, 0, 10, 10)];
        _recordingDot.backgroundColor = [UIColor redColor];
        _recordingDot.layer.cornerRadius = 5;
        [_recordingPanel addSubview:_recordingDot];
        _recordingLabel = [[UILabel alloc] init];
        _recordingLabel.font = [UIFont systemFontOfSize:15];
        _recordingLabel.backgroundColor = [UIColor clearColor];
        _recordingLabel.adjustsFontSizeToFitWidth = true;
        [_recordingPanel addSubview:_recordingLabel];
        _replyPanel = [[UIView alloc] init];
        [self addSubview:_replyPanel];
        _replyBar = [[UIView alloc] init];
        _replyBar.backgroundColor = [KXTheme accentColor];
        [_replyPanel addSubview:_replyBar];
        _replyNameLabel = [[UILabel alloc] init];
        _replyNameLabel.font = [UIFont boldSystemFontOfSize:14];
        _replyNameLabel.textColor = [KXTheme accentColor];
        _replyNameLabel.backgroundColor = [UIColor clearColor];
        [_replyPanel addSubview:_replyNameLabel];
        _replyTextLabel = [[UILabel alloc] init];
        _replyTextLabel.font = [UIFont systemFontOfSize:14];
        _replyTextLabel.backgroundColor = [UIColor clearColor];
        [_replyPanel addSubview:_replyTextLabel];
        _replyCloseButton = [UIButton buttonWithType:UIButtonTypeCustom];
        [_replyCloseButton setTitle:@"✕" forState:UIControlStateNormal];
        [_replyCloseButton setTitleColor:[KXTheme secondaryTextColor] forState:UIControlStateNormal];
        [_replyPanel addSubview:_replyCloseButton];
        _replyPanel.hidden = true;
    }
    return self;
}

- (CGFloat)textHeight {
    CGFloat barWidth = self.bounds.size.width > 0 ? self.bounds.size.width : [UIScreen mainScreen].bounds.size.width;
    CGFloat width = barWidth - 44 - 44 - 16;
    NSString *text = _textView.text.length > 0 ? _textView.text : @"A";
    if ([text hasSuffix:@"\n"]) {
        text = [text stringByAppendingString:@"A"];
    }
    CGSize size = [text sizeWithFont:KXTextFont() constrainedToSize:CGSizeMake(width, 1000) lineBreakMode:NSLineBreakByWordWrapping];
    CGFloat lineHeight = KXTextFont().lineHeight;
    return MIN(MAX(size.height, lineHeight), lineHeight * 5);
}

- (CGFloat)preferredHeight {
    return [self textHeight] + 16 + 12 + (_showsReply ? 44 : 0);
}

- (void)setShowsReply:(bool)showsReply {
    _showsReply = showsReply;
    _replyPanel.hidden = !showsReply;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat scale = [UIScreen mainScreen].scale;
    _hairline.frame = CGRectMake(0, 0, size.width, 1 / scale);
    CGFloat top = 0;
    if (_showsReply) {
        _replyPanel.frame = CGRectMake(0, 0, size.width, 44);
        _replyBar.frame = CGRectMake(14, 7, 2, 30);
        _replyNameLabel.frame = CGRectMake(24, 6, size.width - 24 - 44, 16);
        _replyTextLabel.frame = CGRectMake(24, 22, size.width - 24 - 44, 17);
        _replyCloseButton.frame = CGRectMake(size.width - 44, 0, 44, 44);
        top = 44;
    }
    CGFloat fieldHeight = [self textHeight] + 16;
    _field.frame = CGRectMake(44, top + 6, size.width - 88, fieldHeight);
    _textView.frame = CGRectMake(0, 0, _field.bounds.size.width, fieldHeight);
    _textView.contentInset = UIEdgeInsetsMake(-1, 0, 0, 0);
    _placeholder.frame = CGRectMake(10, 0, _field.bounds.size.width - 20, MIN(fieldHeight, 34));
    _attachButton.frame = CGRectMake(0, size.height - 44, 44, 44);
    _sendButton.frame = CGRectMake(size.width - 44, size.height - 44, 44, 44);
    _micButton.frame = _sendButton.frame;
    _recordingPanel.frame = CGRectMake(0, size.height - 44, size.width - 44, 44);
    _recordingDot.center = CGPointMake(21, 22);
    _recordingLabel.frame = CGRectMake(34, 0, size.width - 44 - 40, 44);
}

- (void)updateButtons {
    bool empty = [_textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length == 0;
    _sendButton.hidden = empty;
    _micButton.hidden = !empty;
}

@end

// --- the chat

@interface KXChatController () <UITableViewDataSource, UITableViewDelegate, UITextViewDelegate, UIActionSheetDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@end

@implementation KXChatController {
    NSString *_peer;
    UITableView *_tableView;
    KXInputBar *_inputBar;
    UILabel *_titleLabel;
    UILabel *_statusLabel;
    NSArray *_messages;      // oldest first, server messages then local ones
    NSArray *_items;         // KXChatItem with date rows
    NSMutableDictionary *_itemCache;
    NSMutableDictionary *_previousItems; // while the rows are built again
    int _shownCount;
    int32_t _beforeId;       // only messages before this id are shown; 0: up to the newest
    NSUInteger _localCount;  // messages not sent yet, as of the last reload
    bool _movingWindow;
    bool _reloadScheduled;
    bool _titleScheduled;
    bool _loadingOlder;
    bool _reachedStart;
    CGFloat _keyboardHeight;
    int32_t _replyToId;
    KXChatItem *_actionItem;
    NSDate *_typingUntil;
    NSString *_typingName;
    bool _canWrite;
    NSURL *_sheetURL;
    AVPlayer *_roundPlayer;
    AVPlayerLayer *_roundLayer;
    int32_t _roundMessageId;
    KXVoiceRecorder *_recorder;
    NSTimer *_voiceTimer;
    bool _recordCancelled;
}


- (instancetype)initWithPeer:(NSString *)peer {
    self = [super initWithNibName:nil bundle:nil];
    if (self != nil) {
        _peer = peer;
        _shownCount = KXFirstMessages;
        _itemCache = [[NSMutableDictionary alloc] init];
        self.hidesBottomBarWhenPushed = true;
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(messagesChanged:) name:KXMessagesChangedNotification object:nil];
        [center addObserver:self selector:@selector(outgoingChanged:) name:KXOutgoingStateChangedNotification object:nil];
        [center addObserver:self selector:@selector(peersChanged:) name:KXPeersChangedNotification object:nil];
        [center addObserver:self selector:@selector(typing:) name:KXTypingNotification object:nil];
        [center addObserver:self selector:@selector(voiceChanged:) name:KXVoicePlayerChangedNotification object:nil];
        [center addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillShowNotification object:nil];
        [center addObserver:self selector:@selector(keyboardWillChange:) name:UIKeyboardWillHideNotification object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _tableView.delegate = nil;
    _tableView.dataSource = nil;
}

- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:[UIScreen mainScreen].applicationFrame];
    view.backgroundColor = [KXTheme chatBackgroundColor];
    self.view = view;
    _tableView = [[UITableView alloc] initWithFrame:view.bounds style:UITableViewStylePlain];
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.backgroundView = nil;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    [view addSubview:_tableView];
    _inputBar = [[KXInputBar alloc] init];
    _inputBar.textView.delegate = self;
    [_inputBar.sendButton addTarget:self action:@selector(send) forControlEvents:UIControlEventTouchUpInside];
    [_inputBar.attachButton addTarget:self action:@selector(attach) forControlEvents:UIControlEventTouchUpInside];
    [_inputBar.micButton addTarget:self action:@selector(recordStart) forControlEvents:UIControlEventTouchDown];
    [_inputBar.micButton addTarget:self action:@selector(recordFinish) forControlEvents:UIControlEventTouchUpInside];
    [_inputBar.micButton addTarget:self action:@selector(recordCancel) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_inputBar.micButton addTarget:self action:@selector(recordDragged) forControlEvents:UIControlEventTouchDragExit | UIControlEventTouchDragEnter];
    [_inputBar updateButtons];
    [_inputBar.replyCloseButton addTarget:self action:@selector(cancelReply) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:_inputBar];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tableTapped:)];
    tap.cancelsTouchesInView = false;
    [_tableView addGestureRecognizer:tap];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tablePressed:)];
    [_tableView addGestureRecognizer:press];

    UIView *titleView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 200, 44)];
    titleView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 4, 200, 20)];
    _titleLabel.font = [UIFont boldSystemFontOfSize:16];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.backgroundColor = [UIColor clearColor];
    _titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [titleView addSubview:_titleLabel];
    _statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 24, 200, 16)];
    _statusLabel.font = [UIFont systemFontOfSize:12];
    _statusLabel.textColor = [KXTheme secondaryTextColor];
    _statusLabel.textAlignment = NSTextAlignmentCenter;
    _statusLabel.backgroundColor = [UIColor clearColor];
    _statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [titleView addSubview:_statusLabel];
    UITapGestureRecognizer *titleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openProfile)];
    [titleView addGestureRecognizer:titleTap];
    self.navigationItem.titleView = titleView;
    UIButton *avatarButton = [UIButton buttonWithType:UIButtonTypeCustom];
    avatarButton.frame = CGRectMake(0, 0, 34, 34);
    __weak UIButton *weakButton = avatarButton;
    UIImage *avatar = [[KXFiles shared] avatarForPeer:_peer side:34 completion:^(UIImage *image) {
        [weakButton setImage:image forState:UIControlStateNormal];
    }];
    [avatarButton setImage:avatar forState:UIControlStateNormal];
    [avatarButton addTarget:self action:@selector(openProfile) forControlEvents:UIControlEventTouchUpInside];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:avatarButton];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self updateTitle];
    [self reloadMessagesScrollToBottom:true];
    if (_messages.count < 20) {
        [self loadOlderFromServer];
    } else {
        // refresh the newest messages: the store may have missed some while kx7 was closed
        [[KXAccount shared] loadHistoryForPeer:_peer offsetId:0 completion:nil];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [KXAccount shared].visiblePeer = _peer;
    [self layoutViews];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self markRead];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopRound];
    [self recordCancel];
    [[KXVoicePlayer shared] stop];
    if ([[KXAccount shared].visiblePeer isEqualToString:_peer]) {
        [KXAccount shared].visiblePeer = nil;
    }
    [_inputBar.textView resignFirstResponder];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutViews];
}

- (void)layoutViews {
    CGSize size = self.view.bounds.size;
    _canWrite = [KXPeers canWriteToPeer:_peer];
    _inputBar.hidden = !_canWrite;
    CGFloat barHeight = _canWrite ? [_inputBar preferredHeight] : 0;
    CGFloat bottom = size.height - _keyboardHeight;
    _inputBar.frame = CGRectMake(0, bottom - barHeight, size.width, barHeight);
    CGRect tableFrame = CGRectMake(0, 0, size.width, bottom - barHeight);
    if (!CGRectEqualToRect(_tableView.frame, tableFrame)) {
        bool atBottom = [self isAtBottom];
        CGFloat oldWidth = _tableView.frame.size.width;
        _tableView.frame = tableFrame;
        if (oldWidth != size.width) {
            [_tableView reloadData];
        }
        if (atBottom) {
            [self scrollToBottomAnimated:false];
        }
    }
}

- (void)keyboardWillChange:(NSNotification *)notification {
    CGRect frame = [notification.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    frame = [self.view convertRect:frame fromView:nil];
    CGFloat height = [notification.name isEqualToString:UIKeyboardWillHideNotification] ? 0 : MAX(0, self.view.bounds.size.height - frame.origin.y);
    NSTimeInterval duration = [notification.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationCurve curve = (UIViewAnimationCurve)[notification.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue];
    bool atBottom = [self isAtBottom];
    _keyboardHeight = height;
    [UIView animateWithDuration:duration delay:0 options:(UIViewAnimationOptions)(curve << 16) | UIViewAnimationOptionBeginFromCurrentState animations:^{
        [self layoutViews];
        if (atBottom || height > 0) {
            [self scrollToBottomAnimated:false];
        }
    } completion:nil];
}

- (bool)isAtBottom {
    return _beforeId == 0 && _tableView.contentOffset.y + _tableView.bounds.size.height >= _tableView.contentSize.height - 40;
}

- (void)scrollToBottomAnimated:(bool)animated {
    if (_items.count > 0) {
        [_tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)_items.count - 1 inSection:0] atScrollPosition:UITableViewScrollPositionBottom animated:animated];
    }
}

// --- title

- (void)updateTitle {
    _titleLabel.text = [KXPeers titleForPeer:_peer];
    if (_typingUntil != nil && [_typingUntil timeIntervalSinceNow] > 0) {
        _statusLabel.text = _typingName != nil ? [NSString stringWithFormat:@"%@ печатает…", _typingName] : @"печатает…";
        _statusLabel.textColor = [KXTheme accentColor];
    } else {
        _statusLabel.text = [KXPeers statusTextForPeer:_peer];
        KXTLObject *user = KXPeerKeyKind(_peer) == 'u' ? [[KXStore shared] userWithId:KXPeerKeyId(_peer)] : nil;
        _statusLabel.textColor = [[user object:@"status"] is:@"userStatusOnline"] ? [KXTheme accentColor] : [KXTheme secondaryTextColor];
    }
}

- (void)typing:(NSNotification *)notification {
    if (![notification.userInfo[@"peer"] isEqualToString:_peer]) {
        return;
    }
    _typingUntil = [NSDate dateWithTimeIntervalSinceNow:6.0];
    _typingName = nil;
    if (KXPeerKeyKind(_peer) != 'u') {
        KXTLObject *user = [[KXStore shared] userWithId:[notification.userInfo[@"userId"] longLongValue]];
        _typingName = user != nil ? [user string:@"first_name"] : nil;
    }
    [self updateTitle];
    [self performSelector:@selector(updateTitle) withObject:nil afterDelay:6.1];
}

- (void)peersChanged:(NSNotification *)__unused notification {
    // every message of a group brings its sender
    if (!_titleScheduled) {
        _titleScheduled = true;
        [self performSelector:@selector(updateTitleAfterChange) withObject:nil afterDelay:0.5];
    }
}

- (void)updateTitleAfterChange {
    _titleScheduled = false;
    [self updateTitle];
}

- (void)openProfile {
    [self.navigationController pushViewController:[[KXProfileController alloc] initWithPeer:_peer] animated:true];
}

// --- messages

- (void)messagesChanged:(NSNotification *)notification {
    if (![notification.userInfo[@"peer"] isEqualToString:_peer]) {
        return;
    }
    // one reload for all the messages that come meanwhile
    if (!_reloadScheduled) {
        _reloadScheduled = true;
        [self performSelector:@selector(reloadAfterChange) withObject:nil afterDelay:0.2];
    }
}

- (void)outgoingChanged:(NSNotification *)notification {
    if ([notification.userInfo[@"peer"] isEqualToString:_peer]) {
        [_itemCache removeAllObjects];
        [self reloadAfterChange];
    }
}

- (int32_t)newestMessageId {
    for (KXTLObject *message in [_messages reverseObjectEnumerator]) {
        int32_t messageId = [message int32:@"id"];
        if (messageId > 0) {
            return messageId;
        }
    }
    return 0;
}

- (void)reloadAfterChange {
    _reloadScheduled = false;
    NSUInteger localBefore = _localCount;
    NSUInteger localNow = [[KXStore shared] localMessagesForPeer:_peer].count;
    if (_beforeId != 0 && localNow > localBefore) {
        // you wrote something while reading old messages: back to the newest ones
        [self reloadMessagesScrollToBottom:true];
        return;
    }
    bool atBottom = [self isAtBottom];
    int32_t newestBefore = [self newestMessageId];
    if (atBottom || localNow > localBefore) {
        [self reloadMessagesScrollToBottom:false];
        [self scrollToBottomAnimated:[self newestMessageId] != newestBefore || _localCount != localBefore];
    } else {
        [self reloadKeepingPosition];
    }
    if (self.view.window != nil) {
        [self markRead];
    }
}

// Reads the messages again and leaves the ones on screen where they are, whatever was added or dropped around them
- (void)reloadKeepingPosition {
    int32_t anchorId = 0;
    CGFloat anchorY = 0;
    for (NSIndexPath *indexPath in _tableView.indexPathsForVisibleRows) {
        KXChatItem *item = indexPath.row < (NSInteger)_items.count ? _items[indexPath.row] : nil;
        if (item.message != nil) {
            anchorId = [item.message int32:@"id"];
            anchorY = [_tableView rectForRowAtIndexPath:indexPath].origin.y - _tableView.contentOffset.y;
            break;
        }
    }
    [self reloadMessagesScrollToBottom:false];
    [_tableView layoutIfNeeded];
    if (anchorId == 0) {
        return;
    }
    for (NSUInteger i = 0; i < _items.count; i++) {
        KXChatItem *item = _items[i];
        if (item.message != nil && [item.message int32:@"id"] == anchorId) {
            CGFloat y = [_tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)i inSection:0]].origin.y - anchorY;
            _tableView.contentOffset = CGPointMake(0, MAX(0, MIN(y, _tableView.contentSize.height - _tableView.bounds.size.height)));
            break;
        }
    }
}

- (void)reloadMessagesScrollToBottom:(bool)scroll {
    KXStore *store = [KXStore shared];
    if (scroll) {
        // the newest messages, however far back the chat was open
        _beforeId = 0;
        if (_shownCount > KXFirstMessages) {
            _shownCount = KXFirstMessages;
            _reachedStart = false;
        }
    }
    NSArray *server = [[[store messagesForPeer:_peer beforeId:_beforeId limit:_shownCount] reverseObjectEnumerator] allObjects];
    NSArray *local = [store localMessagesForPeer:_peer];
    _localCount = local.count;
    if (_beforeId != 0) {
        local = @[];
    }
    _messages = [server arrayByAddingObjectsFromArray:local];
    [self buildItems];
    [_tableView reloadData];
    if (scroll) {
        [_tableView layoutIfNeeded];
        [self scrollToBottomAnimated:false];
    }
}

- (KXTLObject *)messageAtIndex:(NSUInteger)index {
    return _messages[index];
}

- (void)buildItems {
    NSMutableArray *items = [[NSMutableArray alloc] init];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *lastDay = nil;
    // only the rows still shown stay in the cache
    _previousItems = _itemCache;
    _itemCache = [[NSMutableDictionary alloc] init];
    for (KXTLObject *message in _messages) {
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:[message int32:@"date"]];
        NSDateComponents *day = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:date];
        if (lastDay == nil || day.day != lastDay.day || day.month != lastDay.month || day.year != lastDay.year) {
            KXChatItem *dateItem = [[KXChatItem alloc] init];
            dateItem.kind = KXItemKindDate;
            dateItem.text = [KXChatController dayString:date];
            [items addObject:dateItem];
            lastDay = day;
        }
        [items addObject:[self itemForMessage:message]];
    }
    _items = items;
    _previousItems = nil;
}

+ (NSString *)dayString:(NSDate *)date {
    static NSDateFormatter *formatter = nil;
    static NSDateFormatter *yearFormatter = nil;
    if (formatter == nil) {
        formatter = [[NSDateFormatter alloc] init];
        formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"ru_RU"];
        formatter.dateFormat = @"d MMMM";
        yearFormatter = [[NSDateFormatter alloc] init];
        yearFormatter.locale = formatter.locale;
        yearFormatter.dateFormat = @"d MMMM yyyy";
    }
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSUInteger units = NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit;
    NSDateComponents *now = [calendar components:units fromDate:[NSDate date]];
    NSDateComponents *then = [calendar components:units fromDate:date];
    if (now.year == then.year && now.month == then.month && now.day == then.day) {
        return @"Сегодня";
    }
    return now.year == then.year ? [formatter stringFromDate:date] : [yearFormatter stringFromDate:date];
}

- (KXChatItem *)itemForMessage:(KXTLObject *)message {
    NSString *cacheKey = [NSString stringWithFormat:@"%d_%d_%d", [message int32:@"id"], [message int32:@"edit_date"], (int)[message string:@"message"].length];
    KXChatItem *cached = _itemCache[cacheKey] ?: _previousItems[cacheKey];
    if (cached != nil) {
        _itemCache[cacheKey] = cached;
        cached.message = message; // a fresh copy from the store: same content, current flags
        return cached;
    }
    KXChatItem *item = [[KXChatItem alloc] init];
    item.message = message;
    item.outgoing = [message flag:@"out"] && ![message flag:@"post"];
    item.time = [KXPeers timeString:[message int32:@"date"]];
    if ([message is:@"messageService"]) {
        item.kind = KXItemKindService;
        item.text = [KXPeers serviceTextForMessage:message];
        _itemCache[cacheKey] = item;
        return item;
    }
    item.kind = KXItemKindText;
    item.text = [message string:@"message"] ?: @"";
    if (!item.outgoing && KXPeerKeyKind(_peer) != 'u' && ![KXPeers isChannelBroadcast:_peer]) {
        item.senderName = [KXPeers senderNameOfMessage:message];
    }
    KXTLObject *forward = [message object:@"fwd_from"];
    if (forward != nil) {
        NSString *from = [forward string:@"from_name"];
        KXTLObject *fromPeer = [forward object:@"from_id"];
        if (from.length == 0 && fromPeer != nil) {
            from = [KXPeers titleForPeer:KXPeerKeyFromPeer(fromPeer)];
        }
        item.forwardName = from.length > 0 ? from : @"скрытого пользователя";
    }
    KXTLObject *replyHeader = [message object:@"reply_to"];
    int32_t replyId = [replyHeader int32:@"reply_to_msg_id"];
    if (replyId != 0) {
        KXTLObject *replied = [[KXStore shared] messageWithId:replyId peer:_peer];
        if (replied != nil) {
            NSString *name = [replied flag:@"out"] ? [KXPeers nameOfUser:[[KXStore shared] userWithId:[KXAccount shared].userId]] : [KXPeers senderNameOfMessage:replied];
            item.replyName = name.length > 0 ? name : [KXPeers titleForPeer:_peer];
            item.replyText = [KXPeers previewTextForMessage:replied];
        } else {
            item.replyName = @"Ответ";
            item.replyText = @"Сообщение";
        }
    }
    KXTLObject *media = [message object:@"media"];
    if ([media is:@"messageMediaPhoto"] && [media object:@"photo"] != nil && [[media object:@"photo"] is:@"photo"]) {
        item.kind = KXItemKindPhoto;
        item.photo = [media object:@"photo"];
        KXTLObject *size = [KXFiles bestSizeOfPhoto:item.photo maxSide:800];
        item.mediaSize = CGSizeMake(MAX(1, [size int32:@"w"]), MAX(1, [size int32:@"h"]));
    } else if ([media is:@"messageMediaDocument"] && [[media object:@"document"] is:@"document"]) {
        KXTLObject *document = [media object:@"document"];
        item.document = document;
        item.kind = KXItemKindDocument;
        item.documentTitle = [KXFiles fileNameOfDocument:document];
        item.documentSubtitle = [KXFiles sizeString:[document int64:@"size"]];
        for (KXTLObject *attribute in [document array:@"attributes"]) {
            if ([attribute is:@"documentAttributeSticker"]) {
                item.kind = KXItemKindSticker;
                NSString *alt = [attribute string:@"alt"];
                item.text = alt.length > 0 ? alt : @"🙂";
                item.mediaSize = CGSizeMake(512, 512);
                for (KXTLObject *size in [document array:@"attributes"]) {
                    if (([size is:@"documentAttributeImageSize"] || [size is:@"documentAttributeVideo"]) && [size int32:@"w"] > 0 && [size int32:@"h"] > 0) {
                        item.mediaSize = CGSizeMake([size int32:@"w"], [size int32:@"h"]);
                    }
                }
                break;
            } else if ([attribute is:@"documentAttributeVideo"] && ![attribute flag:@"round_message"]) {
                item.kind = KXItemKindVideo;
                item.mediaSize = CGSizeMake(MAX(1, [attribute int32:@"w"]), MAX(1, [attribute int32:@"h"]));
            } else if ([attribute is:@"documentAttributeVideo"]) {
                item.kind = KXItemKindRound;
                item.mediaSize = CGSizeMake(200, 200);
            } else if ([attribute is:@"documentAttributeAudio"]) {
                if ([attribute flag:@"voice"]) {
                    item.documentTitle = @"Голосовое сообщение";
                    item.voice = true;
                    item.waveform = [attribute[@"waveform"] isKindOfClass:[NSData class]] ? attribute[@"waveform"] : nil;
                    item.duration = [attribute int32:@"duration"];
                } else {
                    NSString *title = [attribute string:@"title"];
                    NSString *performer = [attribute string:@"performer"];
                    if (title.length > 0) {
                        item.documentTitle = performer.length > 0 ? [NSString stringWithFormat:@"%@ — %@", performer, title] : title;
                    }
                }
                item.documentSubtitle = item.voice ? KXDurationString([attribute int32:@"duration"]) : [NSString stringWithFormat:@"%@, %@", KXDurationString([attribute int32:@"duration"]), [KXFiles sizeString:[document int64:@"size"]]];
            }
        }
    } else if (media != nil && ![media is:@"messageMediaEmpty"] && ![media is:@"messageMediaWebPage"]) {
        NSString *description = [KXPeers previewTextForMessage:[message withFields:@{@"message": @""}]];
        item.text = item.text.length > 0 ? [NSString stringWithFormat:@"%@\n%@", description, item.text] : description;
    }
    _itemCache[cacheKey] = item;
    return item;
}

- (void)layoutItem:(KXChatItem *)item width:(CGFloat)width {
    if (item.layoutWidth == width) {
        return;
    }
    item.layoutWidth = width;
    if (item.kind == KXItemKindService || item.kind == KXItemKindDate) {
        UIFont *font = [UIFont boldSystemFontOfSize:13];
        CGSize size = [item.text sizeWithFont:font constrainedToSize:CGSizeMake(width - 80, 1000) lineBreakMode:NSLineBreakByWordWrapping];
        size = CGSizeMake(ceilf((float)size.width), ceilf((float)size.height));
        item.textFrame = CGRectMake(floorf((float)(width - size.width) / 2), 8, size.width, size.height);
        item.height = size.height + 16;
        return;
    }
    if (item.kind == KXItemKindRound) {
        CGFloat side = 200;
        CGFloat x = item.outgoing ? width - 10 - side : 12;
        CGFloat timeWidth = [item.time sizeWithFont:KXSmallFont()].width + (item.outgoing ? 19 : 0);
        item.bubbleFrame = CGRectMake(x, 0, side, side);
        item.mediaFrame = CGRectMake(x, 2, side, side);
        item.nameFrame = CGRectZero;
        item.forwardFrame = CGRectZero;
        item.replyFrame = CGRectZero;
        item.textFrame = CGRectZero;
        item.timeFrame = CGRectMake(item.outgoing ? x + side - timeWidth : x + side - timeWidth, side + 5, timeWidth, 15);
        item.height = side + 26;
        return;
    }
    CGFloat maxBubble = floorf((float)width * 0.78f);
    CGFloat inner = maxBubble - KXBubbleTail - 22;
    CGFloat contentWidth = 0;
    CGFloat y = 7;
    CGSize nameSize = CGSizeZero, forwardSize = CGSizeZero, textSize = CGSizeZero;
    if (item.senderName != nil) {
        nameSize = [item.senderName sizeWithFont:KXNameFont()];
        contentWidth = MAX(contentWidth, MIN(inner, nameSize.width));
    }
    if (item.forwardName != nil) {
        forwardSize = [[@"Переслано от " stringByAppendingString:item.forwardName] sizeWithFont:[UIFont systemFontOfSize:13]];
        contentWidth = MAX(contentWidth, MIN(inner, forwardSize.width));
    }
    if (item.replyName != nil) {
        CGFloat replyWidth = MAX([item.replyName sizeWithFont:[UIFont boldSystemFontOfSize:13]].width, [item.replyText ?: @"" sizeWithFont:[UIFont systemFontOfSize:13]].width) + 8;
        contentWidth = MAX(contentWidth, MIN(inner, replyWidth));
    }
    CGSize mediaSize = CGSizeZero;
    if (item.kind == KXItemKindPhoto || item.kind == KXItemKindVideo) {
        CGFloat maxSide = MIN(inner, 220);
        CGFloat scale = MIN(maxSide / item.mediaSize.width, maxSide / item.mediaSize.height);
        mediaSize = CGSizeMake(MAX(100, floorf((float)(item.mediaSize.width * scale))), MAX(80, floorf((float)(item.mediaSize.height * scale))));
        contentWidth = MAX(contentWidth, mediaSize.width);
    } else if (item.kind == KXItemKindDocument) {
        CGFloat titleWidth = MAX([item.documentTitle sizeWithFont:[UIFont boldSystemFontOfSize:15]].width, [item.documentSubtitle sizeWithFont:[UIFont systemFontOfSize:13]].width);
        mediaSize = CGSizeMake(MIN(inner, item.voice ? 52 + MIN(160, 60 + item.duration * 4) : 52 + titleWidth), 44);
        contentWidth = MAX(contentWidth, mediaSize.width);
    } else if (item.kind == KXItemKindSticker) {
        CGFloat side = 150;
        CGFloat scale = MIN(side / MAX(1, item.mediaSize.width), side / MAX(1, item.mediaSize.height));
        mediaSize = CGSizeMake(floorf((float)(item.mediaSize.width * scale)), floorf((float)(item.mediaSize.height * scale)));
        CGFloat timeW = [item.time sizeWithFont:KXSmallFont()].width + (item.outgoing ? 19 : 0);
        CGFloat x = item.outgoing ? width - 10 - mediaSize.width : 12;
        item.mediaFrame = CGRectMake(x, 2, mediaSize.width, mediaSize.height);
        item.textFrame = CGRectZero;
        item.timeFrame = CGRectMake(item.outgoing ? width - 12 - timeW : x + mediaSize.width - timeW, mediaSize.height + 2, timeW, 15);
        item.bubbleFrame = CGRectZero;
        item.nameFrame = CGRectZero;
        item.forwardFrame = CGRectZero;
        item.replyFrame = CGRectZero;
        item.height = mediaSize.height + 22;
        return;
    }
    UIFont *textFont = KXTextFont();
    if (item.text.length > 0) {
        textSize = [item.text sizeWithFont:textFont constrainedToSize:CGSizeMake(inner, 100000) lineBreakMode:NSLineBreakByWordWrapping];
        textSize = CGSizeMake(ceilf((float)textSize.width), ceilf((float)textSize.height));
        contentWidth = MAX(contentWidth, textSize.width);
    }
    CGFloat timeWidth = [item.time sizeWithFont:KXSmallFont()].width + (item.outgoing ? 19 : 0);
    // the time goes after the last line when it fits there, else on its own line
    bool timeInline = false;
    if (item.text.length > 0 && item.kind != KXItemKindSticker) {
        CGFloat lineHeight = textFont.lineHeight;
        bool oneLine = textSize.height <= lineHeight * 1.5f;
        if (oneLine && textSize.width + timeWidth + 8 <= inner) {
            timeInline = true;
            contentWidth = MAX(contentWidth, textSize.width + timeWidth + 8);
        }
    }
    contentWidth = MAX(contentWidth, timeWidth);
    CGFloat bubbleWidth = contentWidth + 22 + KXBubbleTail;
    CGFloat bubbleX = item.outgoing ? width - 6 - bubbleWidth : 6;
    CGFloat contentX = bubbleX + (item.outgoing ? 11 : 11 + KXBubbleTail);
    if (item.senderName != nil) {
        item.nameFrame = CGRectMake(contentX, y, contentWidth, 18);
        y += 19;
    } else {
        item.nameFrame = CGRectZero;
    }
    if (item.forwardName != nil) {
        item.forwardFrame = CGRectMake(contentX, y, contentWidth, 17);
        y += 19;
    } else {
        item.forwardFrame = CGRectZero;
    }
    if (item.replyName != nil) {
        item.replyFrame = CGRectMake(contentX, y, contentWidth, 34);
        y += 38;
    } else {
        item.replyFrame = CGRectZero;
    }
    if (mediaSize.height > 0) {
        if (item.kind == KXItemKindPhoto || item.kind == KXItemKindVideo) {
            bool bare = item.senderName == nil && item.forwardName == nil && item.replyName == nil;
            if (bare) {
                y = 3;
                item.mediaFrame = CGRectMake(bubbleX + (item.outgoing ? 3 : 3 + KXBubbleTail), y, contentWidth + 16, mediaSize.height * (contentWidth + 16) / mediaSize.width);
                contentWidth = item.mediaFrame.size.width - 16;
            } else {
                item.mediaFrame = CGRectMake(contentX, y, contentWidth, mediaSize.height * contentWidth / mediaSize.width);
            }
        } else {
            item.mediaFrame = CGRectMake(contentX, y, contentWidth, mediaSize.height);
        }
        y = CGRectGetMaxY(item.mediaFrame) + 5;
    } else {
        item.mediaFrame = CGRectZero;
    }
    if (item.text.length > 0) {
        if (item.kind == KXItemKindSticker) {
            y = 0;
            item.textFrame = CGRectMake(item.outgoing ? width - 10 - textSize.width : 12, 0, textSize.width, textSize.height);
            item.timeFrame = CGRectMake(item.outgoing ? width - 12 - timeWidth : 12 + textSize.width - timeWidth, textSize.height, timeWidth, 15);
            item.bubbleFrame = CGRectZero;
            item.height = textSize.height + 22;
            return;
        }
        item.textFrame = CGRectMake(contentX, y, textSize.width, textSize.height);
        y += textSize.height;
    } else {
        item.textFrame = CGRectZero;
    }
    if (timeInline) {
        item.timeFrame = CGRectMake(contentX + contentWidth - timeWidth, y - 16, timeWidth, 15);
        y += 7;
    } else {
        item.timeFrame = CGRectMake(contentX + contentWidth - timeWidth, y + 1, timeWidth, 15);
        y += 21;
    }
    item.bubbleFrame = CGRectMake(bubbleX, 0, bubbleWidth, y);
    item.height = y + 4;
}

// --- table

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section {
    return _items.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    KXChatItem *item = _items[indexPath.row];
    [self layoutItem:item width:tableView.bounds.size.width];
    return item.height;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    KXMessageCell *cell = [tableView dequeueReusableCellWithIdentifier:@"message"];
    if (cell == nil) {
        cell = [[KXMessageCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"message"];
    }
    KXChatItem *item = _items[indexPath.row];
    [self layoutItem:item width:tableView.bounds.size.width];
    cell.item = item;
    if (_roundLayer != nil && item.kind == KXItemKindRound && [item.message int32:@"id"] == _roundMessageId) {
        [cell.mediaView.layer addSublayer:_roundLayer];
        cell.roundLayer = _roundLayer;
        cell.playView.hidden = true;
        [cell setNeedsLayout];
    }
    return cell;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (_movingWindow || _loadingOlder || _messages.count == 0) {
        return;
    }
    if (scrollView.contentOffset.y < 300 && !_reachedStart) {
        [self loadOlder];
    } else if (_beforeId != 0 && scrollView.contentOffset.y + scrollView.bounds.size.height > scrollView.contentSize.height - 300) {
        [self showNewer];
    }
}

// Back down a long chat: the next messages come from the store, the oldest are let go
- (void)showNewer {
    _movingWindow = true;
    _beforeId = [[KXStore shared] messageIdAfterCount:KXWindowStep fromId:_beforeId peer:_peer];
    _shownCount = KXMaxMessages;
    _reachedStart = false;
    [self reloadKeepingPosition];
    _movingWindow = false;
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView {
    // keep the keyboard: iOS 6 has no interactive dismiss, and closing it on every scroll is annoying
}

- (void)loadOlder {
    _loadingOlder = true;
    int32_t oldestId = 0;
    for (KXTLObject *message in _messages) {
        int32_t messageId = [message int32:@"id"];
        if (messageId > 0) {
            oldestId = messageId;
            break;
        }
    }
    NSArray *stored = oldestId > 0 ? [[KXStore shared] messagesForPeer:_peer beforeId:oldestId limit:40] : @[];
    if (stored.count >= 20) {
        [self showMoreKeepingPosition:(int)stored.count];
        _loadingOlder = false;
        return;
    }
    [self loadOlderFromServer];
}

- (void)loadOlderFromServer {
    _loadingOlder = true;
    int32_t oldestId = 0;
    for (KXTLObject *message in _messages) {
        int32_t messageId = [message int32:@"id"];
        if (messageId > 0) {
            oldestId = messageId;
            break;
        }
    }
    [[KXAccount shared] loadHistoryForPeer:_peer offsetId:oldestId completion:^(NSUInteger count, bool reachedEnd) {
        self->_reachedStart = reachedEnd;
        if (count > 0) {
            [self showMoreKeepingPosition:(int)count];
        }
        self->_loadingOlder = false;
    }];
}

- (void)showMoreKeepingPosition:(int)count {
    _movingWindow = true;
    if (_items.count == 0) {
        _shownCount += count;
        [self reloadMessagesScrollToBottom:false];
        [_tableView layoutIfNeeded];
        [self scrollToBottomAnimated:false];
    } else {
        _shownCount += count;
        if (_shownCount > KXMaxMessages) {
            // the newest are far below the screen: let them go
            NSArray *newestFirst = [[KXStore shared] messagesForPeer:_peer beforeId:_beforeId limit:KXWindowStep];
            if (newestFirst.count == (NSUInteger)KXWindowStep) {
                _beforeId = [(KXTLObject *)newestFirst.lastObject int32:@"id"];
                _shownCount -= KXWindowStep;
            }
        }
        [self reloadKeepingPosition];
    }
    _movingWindow = false;
}

- (void)markRead {
    if (_beforeId == 0) {
        [[KXAccount shared] markReadPeer:_peer maxId:[self newestMessageId]];
    }
}

- (KXChatItem *)itemAtPoint:(CGPoint)point {
    NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:point];
    if (indexPath == nil) {
        return nil;
    }
    KXChatItem *item = _items[indexPath.row];
    if (item.kind == KXItemKindDate || item.message == nil) {
        return nil;
    }
    return item;
}

- (void)tableTapped:(UITapGestureRecognizer *)recognizer {
    CGPoint point = [recognizer locationInView:_tableView];
    KXChatItem *item = [self itemAtPoint:point];
    NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:point];
    if (item == nil) {
        [_inputBar.textView resignFirstResponder];
        return;
    }
    CGRect cellFrame = [_tableView rectForRowAtIndexPath:indexPath];
    CGPoint inCell = CGPointMake(point.x, point.y - cellFrame.origin.y);
    if ([[KXAccount shared] isFailedMessage:item.message] && CGRectContainsPoint(item.bubbleFrame, inCell)) {
        [self showActionsForItem:item];
    } else if (item.kind == KXItemKindRound && CGRectContainsPoint(item.mediaFrame, inCell)) {
        [self toggleRound:item];
    } else if (item.kind == KXItemKindPhoto && CGRectContainsPoint(item.mediaFrame, inCell)) {
        KXMessageCell *cell = (KXMessageCell *)[_tableView cellForRowAtIndexPath:indexPath];
        [KXMediaViewer showPhoto:item.photo thumbnail:cell.mediaView.image from:self];
    } else if (item.voice && CGRectContainsPoint(CGRectInset(item.mediaFrame, -4, -4), inCell)) {
        [[KXVoicePlayer shared] toggleDocument:item.document];
    } else if ((item.kind == KXItemKindVideo || item.kind == KXItemKindDocument) && CGRectContainsPoint(CGRectInset(item.mediaFrame, -4, -4), inCell)) {
        KXMessageCell *cell = (KXMessageCell *)[_tableView cellForRowAtIndexPath:indexPath];
        [cell.spinner startAnimating];
        [KXMediaViewer openDocument:item.document from:self completion:^{
            [cell.spinner stopAnimating];
        }];
    } else if (!CGRectContainsPoint(item.bubbleFrame, inCell)) {
        [_inputBar.textView resignFirstResponder];
    } else {
        [self openLinkInItem:item];
    }
}

// --- voice messages: hold the microphone to record, release to send, slide off to cancel

- (void)voiceChanged:(NSNotification *)__unused notification {
    [self updateVisibleVoiceCells];
    KXVoicePlayer *player = [KXVoicePlayer shared];
    if (player.documentId != 0 && _recorder == nil) {
        [self startVoiceTimer];
    }
}

- (void)updateVisibleVoiceCells {
    for (UITableViewCell *cell in _tableView.visibleCells) {
        if ([cell isKindOfClass:[KXMessageCell class]]) {
            [(KXMessageCell *)cell updateVoice];
        }
    }
}

- (void)startVoiceTimer {
    if (_voiceTimer == nil) {
        _voiceTimer = [NSTimer scheduledTimerWithTimeInterval:0.2 target:self selector:@selector(voiceTick) userInfo:nil repeats:YES];
    }
}

- (void)voiceTick {
    if (_recorder != nil) {
        int seconds = (int)_recorder.currentTime;
        _inputBar.recordingLabel.text = _recordCancelled
            ? @"Отпустите, чтобы отменить"
            : [NSString stringWithFormat:@"%d:%02d   Отпустите, чтобы отправить. Уведите палец, чтобы отменить", seconds / 60, seconds % 60];
        _inputBar.recordingLabel.textColor = _recordCancelled ? [UIColor redColor] : [UIColor blackColor];
        _inputBar.recordingDot.alpha = 0.35f + 0.65f * _recorder.level;
        if (_recorder.currentTime > 600) {
            [self recordFinish]; // ten minutes at most
        }
        return;
    }
    if ([KXVoicePlayer shared].documentId == 0) {
        [_voiceTimer invalidate];
        _voiceTimer = nil;
    }
    [self updateVisibleVoiceCells];
}

- (void)recordStart {
    [[KXVoicePlayer shared] stop];
    [self stopRound];
    _recorder = [[KXVoiceRecorder alloc] init];
    if (![_recorder start]) {
        _recorder = nil;
        [KXTheme showAlertWithTitle:nil message:@"Не удалось включить микрофон."];
        return;
    }
    _recordCancelled = false;
    _inputBar.recordingPanel.hidden = false;
    [self startVoiceTimer];
    [self voiceTick];
    [[KXAccount shared] sendTypingToPeer:_peer];
}

- (void)recordDragged {
    if (_recorder != nil) {
        _recordCancelled = !_inputBar.micButton.touchInside;
        [self voiceTick];
    }
}

- (void)endRecordingUI {
    _inputBar.recordingPanel.hidden = true;
    [_voiceTimer invalidate];
    _voiceTimer = nil;
    if ([KXVoicePlayer shared].documentId != 0) {
        [self startVoiceTimer];
    }
}

- (void)recordCancel {
    if (_recorder == nil) {
        return;
    }
    [_recorder cancel];
    _recorder = nil;
    [self endRecordingUI];
}

- (void)recordFinish {
    if (_recorder == nil) {
        return;
    }
    KXVoiceRecorder *recorder = _recorder;
    _recorder = nil;
    [self endRecordingUI];
    NSString *peer = _peer;
    [recorder stopWithCompletion:^(NSData *ogg, int duration, NSData *waveform) {
        if (ogg != nil) {
            [[KXAccount shared] sendVoiceData:ogg duration:duration waveform:waveform toPeer:peer];
        }
    }];
}

// --- round videos: play in place, in the circle

- (KXMessageCell *)visibleCellForMessageId:(int32_t)messageId {
    for (KXMessageCell *cell in _tableView.visibleCells) {
        if ([cell isKindOfClass:[KXMessageCell class]] && [cell.item.message int32:@"id"] == messageId) {
            return cell;
        }
    }
    return nil;
}

- (void)stopRound {
    if (_roundPlayer == nil) {
        return;
    }
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:_roundPlayer.currentItem];
    [_roundPlayer pause];
    [_roundLayer removeFromSuperlayer];
    KXMessageCell *cell = [self visibleCellForMessageId:_roundMessageId];
    cell.roundLayer = nil;
    cell.playView.hidden = false;
    _roundPlayer = nil;
    _roundLayer = nil;
    _roundMessageId = 0;
}

- (void)toggleRound:(KXChatItem *)item {
    int32_t messageId = [item.message int32:@"id"];
    if (_roundMessageId == messageId && _roundPlayer != nil) {
        [self stopRound];
        return;
    }
    [self stopRound];
    _roundMessageId = messageId;
    KXMessageCell *cell = [self visibleCellForMessageId:messageId];
    [cell.spinner startAnimating];
    cell.playView.hidden = true;
    [[KXFiles shared] fileForDocument:item.document completion:^(NSString *path) {
        KXMessageCell *current = [self visibleCellForMessageId:messageId];
        [current.spinner stopAnimating];
        if (self->_roundMessageId != messageId) {
            return;
        }
        if (path == nil) {
            current.playView.hidden = false;
            self->_roundMessageId = 0;
            return;
        }
        AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:[NSURL fileURLWithPath:path]];
        self->_roundPlayer = [AVPlayer playerWithPlayerItem:playerItem];
        self->_roundLayer = [AVPlayerLayer playerLayerWithPlayer:self->_roundPlayer];
        self->_roundLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
        if (current != nil) {
            self->_roundLayer.frame = current.mediaView.bounds;
            [current.mediaView.layer addSublayer:self->_roundLayer];
            current.roundLayer = self->_roundLayer;
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(roundFinished:) name:AVPlayerItemDidPlayToEndTimeNotification object:playerItem];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(roundFailed:) name:AVPlayerItemFailedToPlayToEndTimeNotification object:playerItem];
        [self->_roundPlayer play];
    }];
}

- (void)roundFinished:(NSNotification *)__unused notification {
    [self stopRound];
}

- (void)roundFailed:(NSNotification *)__unused notification {
    [self stopRound];
    [KXTheme showAlertWithTitle:nil message:@"Это видео не воспроизводится на этом устройстве."];
}

- (void)openLinkInItem:(KXChatItem *)item {
    // the first link in the text: iOS 6 labels are not tappable per word
    NSString *text = item.text;
    if (text.length == 0) {
        return;
    }
    NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:nil];
    NSTextCheckingResult *match = [detector firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (match.URL != nil) {
        _actionItem = item;
        UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:match.URL.absoluteString delegate:self cancelButtonTitle:@"Отмена" destructiveButtonTitle:nil otherButtonTitles:@"Открыть ссылку", @"Скопировать ссылку", nil];
        sheet.tag = 2;
        _sheetURL = match.URL;
        [sheet showInView:self.view];
    }
}

- (void)tablePressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateBegan) {
        return;
    }
    KXChatItem *item = [self itemAtPoint:[recognizer locationInView:_tableView]];
    if (item != nil && item.kind != KXItemKindService) {
        [self showActionsForItem:item];
    }
}

- (void)showActionsForItem:(KXChatItem *)item {
    _actionItem = item;
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:nil delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
    sheet.tag = 1;
    KXAccount *account = [KXAccount shared];
    if ([account isFailedMessage:item.message]) {
        [sheet addButtonWithTitle:@"Отправить ещё раз"];
        sheet.destructiveButtonIndex = [sheet addButtonWithTitle:@"Удалить"];
    } else if (![account isPendingMessage:item.message]) {
        if (_canWrite) {
            [sheet addButtonWithTitle:@"Ответить"];
        }
        if (item.text.length > 0 && item.kind != KXItemKindSticker) {
            [sheet addButtonWithTitle:@"Скопировать"];
        }
        if (item.kind == KXItemKindPhoto) {
            [sheet addButtonWithTitle:@"Сохранить фото"];
        }
        bool canDelete = KXPeerKeyKind(_peer) != 'h' || item.outgoing;
        if (canDelete) {
            sheet.destructiveButtonIndex = [sheet addButtonWithTitle:@"Удалить у меня"];
            if (item.outgoing || KXPeerKeyKind(_peer) == 'u') {
                [sheet addButtonWithTitle:@"Удалить у всех"];
            }
        }
    }
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"Отмена"];
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex {
    if (buttonIndex == actionSheet.cancelButtonIndex || buttonIndex < 0) {
        return;
    }
    NSString *title = [actionSheet buttonTitleAtIndex:buttonIndex];
    KXChatItem *item = _actionItem;
    KXAccount *account = [KXAccount shared];
    if (actionSheet.tag == 2) {
        NSURL *url = _sheetURL;
        if ([title isEqualToString:@"Открыть ссылку"]) {
            [[UIApplication sharedApplication] openURL:url];
        } else {
            [UIPasteboard generalPasteboard].string = url.absoluteString;
        }
        return;
    }
    if ([title isEqualToString:@"Отправить ещё раз"]) {
        [account resendMessage:item.message];
    } else if ([title isEqualToString:@"Удалить"]) {
        [account discardFailedMessage:item.message];
    } else if ([title isEqualToString:@"Ответить"]) {
        _replyToId = [item.message int32:@"id"];
        NSString *name = item.outgoing ? @"Вы" : ([KXPeers senderNameOfMessage:item.message] ?: [KXPeers titleForPeer:_peer]);
        _inputBar.replyNameLabel.text = [@"Ответ: " stringByAppendingString:name];
        _inputBar.replyTextLabel.text = [KXPeers previewTextForMessage:item.message];
        _inputBar.showsReply = true;
        [self layoutViews];
        [_inputBar.textView becomeFirstResponder];
    } else if ([title isEqualToString:@"Скопировать"]) {
        [UIPasteboard generalPasteboard].string = item.text;
    } else if ([title isEqualToString:@"Сохранить фото"]) {
        [KXMediaViewer savePhoto:item.photo];
    } else if ([title isEqualToString:@"Удалить у меня"]) {
        [account deleteMessages:@[item.message[@"id"]] peer:_peer forEveryone:false];
    } else if ([title isEqualToString:@"Удалить у всех"]) {
        [account deleteMessages:@[item.message[@"id"]] peer:_peer forEveryone:true];
    }
}

// --- input

- (void)textViewDidChange:(UITextView *)textView {
    _inputBar.placeholder.hidden = textView.text.length > 0;
    [_inputBar updateButtons];
    CGFloat height = [_inputBar preferredHeight];
    if (fabs(height - _inputBar.frame.size.height) > 0.5) {
        bool atBottom = [self isAtBottom];
        [UIView animateWithDuration:0.15 animations:^{
            [self layoutViews];
            [self->_inputBar layoutIfNeeded];
            if (atBottom) {
                [self scrollToBottomAnimated:false];
            }
        }];
    }
    if (textView.text.length > 0) {
        [[KXAccount shared] sendTypingToPeer:_peer];
    }
}

- (void)cancelReply {
    _replyToId = 0;
    _inputBar.showsReply = false;
    [self layoutViews];
}

- (void)send {
    NSString *text = [_inputBar.textView.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (text.length == 0) {
        return;
    }
    // Telegram cuts messages at 4096 characters: send longer text in parts
    NSUInteger offset = 0;
    while (offset < text.length) {
        NSUInteger length = MIN((NSUInteger)4096, text.length - offset);
        NSRange range = [text rangeOfComposedCharacterSequencesForRange:NSMakeRange(offset, length)];
        if (NSMaxRange(range) > offset + length && length > 1) {
            range = [text rangeOfComposedCharacterSequencesForRange:NSMakeRange(offset, length - 1)];
        }
        [[KXAccount shared] sendText:[text substringWithRange:range] toPeer:_peer replyTo:offset == 0 ? _replyToId : 0];
        offset = NSMaxRange(range);
    }
    _inputBar.textView.text = @"";
    [self textViewDidChange:_inputBar.textView];
    [self cancelReply];
    [self reloadMessagesScrollToBottom:true];
}

- (void)attach {
    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:nil delegate:(id<UIActionSheetDelegate>)self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
    sheet.tag = 3;
    if ([UIImagePickerController isSourceTypeAvailable:UIImagePickerControllerSourceTypeCamera]) {
        [sheet addButtonWithTitle:@"Камера"];
    }
    [sheet addButtonWithTitle:@"Фото из галереи"];
    if ([KXRoundRecorderController isAvailable]) {
        [sheet addButtonWithTitle:@"Видеосообщение"];
    }
    sheet.cancelButtonIndex = [sheet addButtonWithTitle:@"Отмена"];
    [sheet showInView:self.view];
}

- (void)actionSheet:(UIActionSheet *)actionSheet didDismissWithButtonIndex:(NSInteger)buttonIndex {
    if (actionSheet.tag != 3 || buttonIndex == actionSheet.cancelButtonIndex || buttonIndex < 0) {
        return;
    }
    NSString *title = [actionSheet buttonTitleAtIndex:buttonIndex];
    if ([title isEqualToString:@"Видеосообщение"]) {
        [self presentViewController:[[KXRoundRecorderController alloc] initWithPeer:_peer] animated:true completion:nil];
        return;
    }
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = [title isEqualToString:@"Камера"] ? UIImagePickerControllerSourceTypeCamera : UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[@"public.image"]; // kUTTypeImage: Theos' vendor MobileCoreServices headers shadow the SDK's
    picker.delegate = self;
    [self presentViewController:picker animated:true completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:true completion:nil];
    if (image == nil) {
        return;
    }
    NSString *peer = _peer;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        // 1280 px on the long side, like the official apps
        CGSize size = image.size;
        CGFloat scale = MIN(1.0f, 1280.0f / MAX(size.width, size.height));
        CGSize target = CGSizeMake(floorf((float)(size.width * scale)), floorf((float)(size.height * scale)));
        UIGraphicsBeginImageContextWithOptions(target, true, 1.0f);
        [image drawInRect:CGRectMake(0, 0, target.width, target.height)];
        UIImage *scaled = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        NSData *jpeg = UIImageJPEGRepresentation(scaled, 0.8f);
        dispatch_async(dispatch_get_main_queue(), ^{
            [[KXAccount shared] sendPhotoData:jpeg width:(int)target.width height:(int)target.height toPeer:peer];
            [self reloadMessagesScrollToBottom:true];
        });
    });
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:true completion:nil];
}

@end
