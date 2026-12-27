#import "KXFiles.h"

#import <CommonCrypto/CommonDigest.h>
#import <Security/SecRandom.h>
#import <MtProtoKit/MTRpcError.h>
#import "KXTL.h"
#import "KXNetwork.h"
#import "KXStore.h"
#import "KXPeers.h"
#include "src/webp/decode.h"

static const int32_t KXPartSize = 128 * 1024;

@interface KXDownload : NSObject
@property (nonatomic, strong) NSString *key;
@property (nonatomic, strong) KXTLObject *location;
@property (nonatomic) NSInteger datacenterId;
@property (nonatomic, strong) NSMutableData *data;
@property (nonatomic, strong) NSMutableArray *progressBlocks;
@property (nonatomic, strong) NSMutableArray *completions;
@property (nonatomic, strong) id token;
@property (nonatomic) bool started;
@end

@implementation KXDownload
@end

static NSString *KXHash(NSString *key) {
    NSData *data = [key dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t digest[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, digest);
    NSMutableString *result = [[NSMutableString alloc] init];
    for (int i = 0; i < CC_SHA1_DIGEST_LENGTH; i++) {
        [result appendFormat:@"%02x", digest[i]];
    }
    return result;
}

static void KXFreeWebPPixels(void *info, const void *data, size_t size) {
    (void)info;
    (void)size;
    WebPFree((void *)data);
}

// iOS 6 cannot read WebP (stickers): libwebp
UIImage *KXImageFromWebP(NSData *data) {
    int width = 0, height = 0;
    if (data.length < 12 || !WebPGetInfo(data.bytes, data.length, &width, &height) || width <= 0 || height <= 0) {
        return nil;
    }
    uint8_t *pixels = WebPDecodeRGBA(data.bytes, data.length, &width, &height);
    if (pixels == NULL) {
        return nil;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, pixels, (size_t)width * height * 4, KXFreeWebPPixels);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef cgImage = CGImageCreate(width, height, 8, 32, width * 4, space, kCGBitmapByteOrderDefault | kCGImageAlphaLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(provider);
    if (cgImage == NULL) {
        return nil;
    }
    // drawn once into a premultiplied bitmap: what Core Animation shows fastest
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, CGImageGetColorSpace(cgImage), kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    UIImage *result;
    if (context != NULL) {
        CGContextDrawImage(context, CGRectMake(0, 0, width, height), cgImage);
        CGImageRef drawn = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
        result = [UIImage imageWithCGImage:drawn];
        CGImageRelease(drawn);
    } else {
        result = [UIImage imageWithCGImage:cgImage];
    }
    CGImageRelease(cgImage);
    return result;
}

static bool KXIsWebP(NSData *data) {
    const uint8_t *b = data.bytes;
    return data.length > 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0;
}

static UIImage *KXDecodedImage(NSData *data) {
    if (KXIsWebP(data)) {
        return KXImageFromWebP(data);
    }
    UIImage *image = [UIImage imageWithData:data];
    if (image == nil) {
        return nil;
    }
    // draw once here so the main thread does not decode the JPEG while scrolling
    CGImageRef cgImage = image.CGImage;
    size_t width = CGImageGetWidth(cgImage), height = CGImageGetHeight(cgImage);
    if (width == 0 || height == 0 || width * height > 2048 * 2048) {
        return image;
    }
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(NULL, width, height, 8, 0, colorSpace, kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(colorSpace);
    if (context == NULL) {
        return image;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), cgImage);
    CGImageRef decoded = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    UIImage *result = [UIImage imageWithCGImage:decoded scale:image.scale orientation:image.imageOrientation];
    CGImageRelease(decoded);
    return result;
}

static UIImage *KXRoundImage(UIImage *image, CGFloat side) {
    CGFloat scale = [UIScreen mainScreen].scale;
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, scale);
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, side, side)] addClip];
    CGSize size = image.size;
    CGFloat fill = MAX(side / MAX(size.width, 1), side / MAX(size.height, 1));
    CGSize drawn = CGSizeMake(size.width * fill, size.height * fill);
    [image drawInRect:CGRectMake((side - drawn.width) / 2, (side - drawn.height) / 2, drawn.width, drawn.height)];
    UIImage *result = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return result;
}

@implementation KXFiles {
    NSString *_directory;
    NSCache *_images;
    NSMutableDictionary *_downloads; // key -> KXDownload
    NSMutableArray *_queue;          // keys waiting
    int _running;
    dispatch_queue_t _decodeQueue;
}

+ (instancetype)shared {
    static KXFiles *files = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        files = [[KXFiles alloc] init];
    });
    return files;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        NSString *caches = [NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true) firstObject];
        _directory = [caches stringByAppendingPathComponent:@"kx7"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_directory withIntermediateDirectories:true attributes:nil error:nil];
        _images = [[NSCache alloc] init];
        _images.totalCostLimit = 12 * 1024 * 1024; // the 3GS has 256 MB for everything
        _downloads = [[NSMutableDictionary alloc] init];
        _queue = [[NSMutableArray alloc] init];
        _decodeQueue = dispatch_queue_create("kx7.decode", DISPATCH_QUEUE_SERIAL);
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(memoryWarning:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)memoryWarning:(NSNotification *)__unused notification {
    [_images removeAllObjects];
}

// --- disk cache

- (NSString *)cachedPathForKey:(NSString *)key {
    NSString *path = [_directory stringByAppendingPathComponent:KXHash(key)];
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? path : nil;
}

- (NSData *)cachedDataForKey:(NSString *)key {
    return [NSData dataWithContentsOfFile:[_directory stringByAppendingPathComponent:KXHash(key)] options:NSDataReadingMappedIfSafe error:nil];
}

- (void)storeData:(NSData *)data forKey:(NSString *)key {
    [data writeToFile:[_directory stringByAppendingPathComponent:KXHash(key)] atomically:true];
}

- (void)clearCache {
    [_images removeAllObjects];
    [[NSFileManager defaultManager] removeItemAtPath:_directory error:nil];
    [[NSFileManager defaultManager] createDirectoryAtPath:_directory withIntermediateDirectories:true attributes:nil error:nil];
}

// --- downloads

- (bool)isDownloadingKey:(NSString *)key {
    return _downloads[key] != nil;
}

- (void)downloadLocation:(KXTLObject *)location datacenterId:(NSInteger)datacenterId key:(NSString *)key progress:(void (^)(float))progress completion:(void (^)(NSData *))completion {
    NSData *cached = [self cachedDataForKey:key];
    if (cached != nil) {
        if (completion != nil) {
            completion(cached);
        }
        return;
    }
    if (location == nil) {
        if (completion != nil) {
            completion(nil);
        }
        return;
    }
    KXDownload *download = _downloads[key];
    if (download == nil) {
        download = [[KXDownload alloc] init];
        download.key = key;
        download.location = location;
        download.datacenterId = datacenterId;
        download.data = [[NSMutableData alloc] init];
        download.progressBlocks = [[NSMutableArray alloc] init];
        download.completions = [[NSMutableArray alloc] init];
        _downloads[key] = download;
        [_queue addObject:key];
    }
    if (progress != nil) {
        [download.progressBlocks addObject:[progress copy]];
    }
    if (completion != nil) {
        [download.completions addObject:[completion copy]];
    }
    [self startNext];
}

- (void)startNext {
    while (_running < 2 && _queue.count > 0) {
        // newest first: what the user scrolled to now
        NSString *key = [_queue lastObject];
        [_queue removeLastObject];
        KXDownload *download = _downloads[key];
        if (download == nil || download.started) {
            continue;
        }
        download.started = true;
        _running++;
        [self requestPart:download];
    }
}

- (void)requestPart:(KXDownload *)download {
    NSDictionary *args = @{@"location": download.location, @"offset": @(download.data.length), @"limit": @(KXPartSize)};
    __weak KXFiles *weakSelf = self;
    download.token = [[KXNetwork shared] call:@"upload.getFile" args:args datacenterId:download.datacenterId completion:^(KXTLObject *file, MTRpcError *error) {
        KXFiles *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_downloads[download.key] != download) {
            return;
        }
        if (file == nil || ![file is:@"upload.file"]) {
            NSLog(@"[kx7] download %@ failed: %@", download.key, error.errorDescription ?: file.predicate);
            [strongSelf finish:download data:nil];
            return;
        }
        NSData *bytes = file[@"bytes"];
        [download.data appendData:bytes];
        for (void (^progress)(float) in download.progressBlocks) {
            progress(0.0f); // the total size is not always known; the caller shows activity
        }
        if (bytes.length < (NSUInteger)KXPartSize) {
            [strongSelf storeData:download.data forKey:download.key];
            [strongSelf finish:download data:download.data];
        } else {
            [strongSelf requestPart:download];
        }
    }];
}

- (void)finish:(KXDownload *)download data:(NSData *)data {
    [_downloads removeObjectForKey:download.key];
    _running = MAX(0, _running - 1);
    for (void (^completion)(NSData *) in download.completions) {
        completion(data);
    }
    [self startNext];
}

- (void)cancelDownloadForKey:(NSString *)key {
    KXDownload *download = _downloads[key];
    if (download == nil) {
        return;
    }
    [_downloads removeObjectForKey:key];
    [_queue removeObject:key];
    if (download.started) {
        [[KXNetwork shared] cancel:download.token];
        _running = MAX(0, _running - 1);
        [self startNext];
    }
}

// --- uploads

- (void)uploadData:(NSData *)data name:(NSString *)name completion:(void (^)(KXTLObject *))completion {
    int64_t fileId = 0;
    if (SecRandomCopyBytes(kSecRandomDefault, sizeof(fileId), (uint8_t *)&fileId) != 0) {
        fileId = ((int64_t)arc4random() << 32) | arc4random();
    }
    int32_t parts = (int32_t)((data.length + KXPartSize - 1) / KXPartSize);
    bool big = data.length > 10 * 1024 * 1024;
    [self uploadPart:0 parts:parts fileId:fileId data:data big:big attempt:0 completion:^(bool ok) {
        if (!ok) {
            completion(nil);
            return;
        }
        if (big) {
            completion([KXTLObject objectWithPredicate:@"inputFileBig" fields:@{@"id": @(fileId), @"parts": @(parts), @"name": name}]);
        } else {
            completion([KXTLObject objectWithPredicate:@"inputFile" fields:@{@"id": @(fileId), @"parts": @(parts), @"name": name, @"md5_checksum": @""}]);
        }
    }];
}

- (void)uploadPart:(int32_t)part parts:(int32_t)parts fileId:(int64_t)fileId data:(NSData *)data big:(bool)big attempt:(int)attempt completion:(void (^)(bool))completion {
    if (part >= parts) {
        completion(true);
        return;
    }
    NSUInteger offset = (NSUInteger)part * KXPartSize;
    NSData *bytes = [data subdataWithRange:NSMakeRange(offset, MIN((NSUInteger)KXPartSize, data.length - offset))];
    NSString *method = big ? @"upload.saveBigFilePart" : @"upload.saveFilePart";
    NSMutableDictionary *args = [@{@"file_id": @(fileId), @"file_part": @(part), @"bytes": bytes} mutableCopy];
    if (big) {
        args[@"file_total_parts"] = @(parts);
    }
    [[KXNetwork shared] call:method args:args completion:^(id result, MTRpcError *error) {
        if (![result isKindOfClass:[NSNumber class]] || ![result boolValue]) {
            NSLog(@"[kx7] upload part %d failed: %@", part, error.errorDescription);
            if (attempt < 3) {
                [self uploadPart:part parts:parts fileId:fileId data:data big:big attempt:attempt + 1 completion:completion];
            } else {
                completion(false);
            }
            return;
        }
        [self uploadPart:part + 1 parts:parts fileId:fileId data:data big:big attempt:0 completion:completion];
    }];
}

// --- images

- (UIImage *)memoryImageForKey:(NSString *)key {
    return [_images objectForKey:key];
}

- (void)rememberImage:(UIImage *)image forKey:(NSString *)key {
    if (image == nil) {
        return;
    }
    CGSize size = image.size;
    NSUInteger cost = (NSUInteger)(size.width * size.height * image.scale * image.scale * 4);
    [_images setObject:image forKey:key cost:cost];
}

- (void)imageForKey:(NSString *)key location:(KXTLObject *)location datacenterId:(NSInteger)datacenterId completion:(void (^)(UIImage *))completion {
    UIImage *memory = [_images objectForKey:key];
    if (memory != nil) {
        completion(memory);
        return;
    }
    [self downloadLocation:location datacenterId:datacenterId key:key progress:nil completion:^(NSData *data) {
        if (data == nil) {
            completion(nil);
            return;
        }
        dispatch_async(self->_decodeQueue, ^{
            UIImage *image = KXDecodedImage(data);
            dispatch_async(dispatch_get_main_queue(), ^{
                [self rememberImage:image forKey:key];
                completion(image);
            });
        });
    }];
}

+ (UIColor *)avatarColorForPeer:(NSString *)peer {
    static NSArray *colors = nil;
    if (colors == nil) {
        colors = @[
            [UIColor colorWithRed:0.89f green:0.38f blue:0.36f alpha:1.0f],
            [UIColor colorWithRed:0.95f green:0.60f blue:0.25f alpha:1.0f],
            [UIColor colorWithRed:0.56f green:0.45f blue:0.85f alpha:1.0f],
            [UIColor colorWithRed:0.38f green:0.70f blue:0.36f alpha:1.0f],
            [UIColor colorWithRed:0.30f green:0.70f blue:0.78f alpha:1.0f],
            [UIColor colorWithRed:0.33f green:0.55f blue:0.85f alpha:1.0f],
            [UIColor colorWithRed:0.89f green:0.42f blue:0.62f alpha:1.0f]
        ];
    }
    int64_t peerId = KXPeerKeyId(peer);
    return colors[(NSUInteger)((peerId < 0 ? -peerId : peerId) % (int64_t)colors.count)];
}

+ (NSString *)initialsForPeer:(NSString *)peer {
    NSString *title = [KXPeers titleForPeer:peer];
    NSMutableString *initials = [[NSMutableString alloc] init];
    for (NSString *word in [title componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (word.length > 0 && initials.length < 2) {
            NSRange first = [word rangeOfComposedCharacterSequenceAtIndex:0];
            [initials appendString:[[word substringWithRange:first] uppercaseString]];
        }
    }
    return initials;
}

- (UIImage *)placeholderForPeer:(NSString *)peer side:(CGFloat)side {
    NSString *cacheKey = [NSString stringWithFormat:@"placeholder_%@_%d", peer, (int)side];
    UIImage *cached = [_images objectForKey:cacheKey];
    if (cached != nil) {
        return cached;
    }
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, [UIScreen mainScreen].scale);
    [[KXFiles avatarColorForPeer:peer] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(0, 0, side, side)] fill];
    NSString *initials = [KXFiles initialsForPeer:peer];
    UIFont *font = [UIFont boldSystemFontOfSize:floorf((float)side * 0.38f)];
    CGSize textSize = [initials sizeWithFont:font];
    [[UIColor whiteColor] setFill];
    [initials drawAtPoint:CGPointMake(floorf((float)(side - textSize.width) / 2), floorf((float)(side - textSize.height) / 2)) withFont:font];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    [self rememberImage:image forKey:cacheKey];
    return image;
}

- (UIImage *)avatarForPeer:(NSString *)peer side:(CGFloat)side completion:(void (^)(UIImage *))completion {
    KXTLObject *photo = nil;
    unichar kind = KXPeerKeyKind(peer);
    if (kind == 'u') {
        photo = [[[KXStore shared] userWithId:KXPeerKeyId(peer)] object:@"photo"];
    } else {
        photo = [[[KXStore shared] chatForPeer:peer] object:@"photo"];
    }
    if (photo == nil || [photo is:@"userProfilePhotoEmpty"] || [photo is:@"chatPhotoEmpty"]) {
        return [self placeholderForPeer:peer side:side];
    }
    int64_t photoId = [photo int64:@"photo_id"];
    NSString *roundKey = [NSString stringWithFormat:@"avatar_%lld_%d", photoId, (int)side];
    UIImage *round = [_images objectForKey:roundKey];
    if (round != nil) {
        return round;
    }
    KXTLObject *inputPeer = [KXPeers inputPeerForPeer:peer];
    if (inputPeer == nil) {
        return [self placeholderForPeer:peer side:side];
    }
    KXTLObject *location = [KXTLObject objectWithPredicate:@"inputPeerPhotoFileLocation" fields:@{@"peer": inputPeer, @"photo_id": @(photoId)}];
    NSString *fileKey = [NSString stringWithFormat:@"avatar_%lld", photoId];
    [self downloadLocation:location datacenterId:[photo int32:@"dc_id"] key:fileKey progress:nil completion:^(NSData *data) {
        if (data == nil) {
            return;
        }
        dispatch_async(self->_decodeQueue, ^{
            UIImage *image = [UIImage imageWithData:data];
            UIImage *rounded = image != nil ? KXRoundImage(image, side) : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                if (rounded != nil) {
                    [self rememberImage:rounded forKey:roundKey];
                    if (completion != nil) {
                        completion(rounded);
                    }
                }
            });
        });
    }];
    NSData *stripped = photo[@"stripped_thumb"];
    UIImage *blurred = stripped != nil ? [KXFiles imageFromStrippedBytes:stripped] : nil;
    return blurred != nil ? KXRoundImage(blurred, side) : [self placeholderForPeer:peer side:side];
}

// --- photos and documents

+ (KXTLObject *)bestSizeOfPhoto:(KXTLObject *)photo maxSide:(int)maxSide {
    KXTLObject *best = nil;
    int bestSide = 0;
    for (KXTLObject *size in [photo array:@"sizes"]) {
        if (![size is:@"photoSize"] && ![size is:@"photoSizeProgressive"] && ![size is:@"photoCachedSize"]) {
            continue;
        }
        int side = MAX([size int32:@"w"], [size int32:@"h"]);
        if (best == nil || (side <= maxSide && side > bestSide) || (bestSide > maxSide && side < bestSide)) {
            best = size;
            bestSide = side;
        }
    }
    return best;
}

+ (NSString *)keyForPhoto:(KXTLObject *)photo size:(KXTLObject *)size {
    NSString *type = [size string:@"type"] ?: @"";
    if ([type hasPrefix:@"local_"]) {
        return type;
    }
    return [NSString stringWithFormat:@"photo_%lld_%@", [photo int64:@"id"], type];
}

+ (KXTLObject *)locationForPhoto:(KXTLObject *)photo size:(KXTLObject *)size {
    if ([[size string:@"type"] hasPrefix:@"local_"]) {
        return nil;
    }
    return [KXTLObject objectWithPredicate:@"inputPhotoFileLocation" fields:@{
        @"id": photo[@"id"] ?: @0,
        @"access_hash": photo[@"access_hash"] ?: @0,
        @"file_reference": photo[@"file_reference"] ?: [NSData data],
        @"thumb_size": [size string:@"type"] ?: @""
    }];
}

+ (UIImage *)imageFromStrippedBytes:(NSData *)bytes {
    static NSData *header = nil;
    if (header == nil) {
        header = [[NSData alloc] initWithBase64Encoding:@"/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDACgcHiMeGSgjISMtKygwPGRBPDc3PHtYXUlkkYCZlo+AjIqgtObDoKrarYqMyP/L2u71////m8H////6/+b9//j/2wBDASstLTw1PHZBQXb4pYyl+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj/wAARCAAAAAADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwA="];
    }
    const uint8_t *b = bytes.bytes;
    if (bytes.length < 3 || b[0] != 1 || header.length < 167) {
        return nil;
    }
    NSMutableData *jpeg = [header mutableCopy];
    [jpeg appendBytes:b + 3 length:bytes.length - 3];
    uint8_t footer[2] = { 0xff, 0xd9 };
    [jpeg appendBytes:footer length:2];
    uint8_t *j = jpeg.mutableBytes;
    j[164] = b[1];
    j[166] = b[2];
    return [UIImage imageWithData:jpeg];
}

+ (UIImage *)strippedThumbnailOfPhoto:(KXTLObject *)photo {
    for (KXTLObject *size in [photo array:@"sizes"]) {
        if ([size is:@"photoStrippedSize"]) {
            return [self imageFromStrippedBytes:size[@"bytes"]];
        }
        if ([size is:@"photoCachedSize"]) {
            return [UIImage imageWithData:size[@"bytes"]];
        }
    }
    return nil;
}

+ (NSString *)fileNameOfDocument:(KXTLObject *)document {
    for (KXTLObject *attribute in [document array:@"attributes"]) {
        if ([attribute is:@"documentAttributeFilename"]) {
            NSString *name = [attribute string:@"file_name"];
            if (name.length > 0) {
                return [name stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
            }
        }
    }
    NSString *mime = [document string:@"mime_type"] ?: @"";
    NSString *extension = @"bin";
    NSDictionary *known = @{@"image/jpeg": @"jpg", @"image/png": @"png", @"image/gif": @"gif", @"video/mp4": @"mp4", @"audio/mpeg": @"mp3", @"audio/ogg": @"ogg", @"application/pdf": @"pdf", @"audio/mp4": @"m4a", @"video/quicktime": @"mov"};
    if (known[mime] != nil) {
        extension = known[mime];
    }
    return [NSString stringWithFormat:@"file_%lld.%@", [document int64:@"id"], extension];
}

+ (NSString *)keyForDocument:(KXTLObject *)document {
    return [NSString stringWithFormat:@"doc_%lld", [document int64:@"id"]];
}

+ (KXTLObject *)locationForDocument:(KXTLObject *)document {
    return [KXTLObject objectWithPredicate:@"inputDocumentFileLocation" fields:@{
        @"id": document[@"id"] ?: @0,
        @"access_hash": document[@"access_hash"] ?: @0,
        @"file_reference": document[@"file_reference"] ?: [NSData data],
        @"thumb_size": @""
    }];
}

+ (NSString *)sizeString:(int64_t)size {
    if (size < 1024) {
        return [NSString stringWithFormat:@"%lld Б", size];
    } else if (size < 1024 * 1024) {
        return [NSString stringWithFormat:@"%.1f КБ", size / 1024.0];
    }
    return [NSString stringWithFormat:@"%.1f МБ", size / (1024.0 * 1024.0)];
}

+ (KXTLObject *)videoAttributeOfDocument:(KXTLObject *)document {
    for (KXTLObject *attribute in [document array:@"attributes"]) {
        if ([attribute is:@"documentAttributeVideo"]) {
            return attribute;
        }
    }
    return nil;
}

+ (KXTLObject *)thumbnailLocationOfDocument:(KXTLObject *)document key:(NSString **)key maxSide:(int)maxSide {
    KXTLObject *best = nil;
    for (KXTLObject *thumb in [document array:@"thumbs"]) {
        if (![thumb is:@"photoSize"] && ![thumb is:@"photoSizeProgressive"]) {
            continue;
        }
        int side = MAX([thumb int32:@"w"], [thumb int32:@"h"]);
        int bestSide = MAX([best int32:@"w"], [best int32:@"h"]);
        if (best == nil || (side <= maxSide && side > bestSide) || (bestSide > maxSide && side < bestSide)) {
            best = thumb;
        }
    }
    if (best == nil) {
        return nil;
    }
    if (key != NULL) {
        *key = [NSString stringWithFormat:@"docthumb_%lld_%@", [document int64:@"id"], [best string:@"type"]];
    }
    return [KXTLObject objectWithPredicate:@"inputDocumentFileLocation" fields:@{
        @"id": document[@"id"] ?: @0, @"access_hash": document[@"access_hash"] ?: @0,
        @"file_reference": document[@"file_reference"] ?: [NSData data], @"thumb_size": [best string:@"type"] ?: @""}];
}

+ (UIImage *)strippedThumbnailOfDocument:(KXTLObject *)document {
    for (KXTLObject *thumb in [document array:@"thumbs"]) {
        if ([thumb is:@"photoStrippedSize"]) {
            return [self imageFromStrippedBytes:thumb[@"bytes"]];
        }
    }
    return nil;
}

- (NSString *)tempPathForDocument:(KXTLObject *)document {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"open_%lld", [document int64:@"id"]]];
    return [directory stringByAppendingPathComponent:[KXFiles fileNameOfDocument:document]];
}

- (NSString *)readyFileForDocument:(KXTLObject *)document {
    NSString *path = [self tempPathForDocument:document];
    if ([[NSFileManager defaultManager] fileExistsAtPath:path]) {
        return path;
    }
    NSString *cached = [self cachedPathForKey:[KXFiles keyForDocument:document]];
    if (cached == nil) {
        return nil;
    }
    [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:true attributes:nil error:nil];
    // a hard link costs no space; a copy when the system refuses one
    if (![[NSFileManager defaultManager] linkItemAtPath:cached toPath:path error:nil]) {
        [[NSFileManager defaultManager] copyItemAtPath:cached toPath:path error:nil];
    }
    return [[NSFileManager defaultManager] fileExistsAtPath:path] ? path : nil;
}

- (void)fileForDocument:(KXTLObject *)document completion:(void (^)(NSString *))completion {
    NSString *ready = [self readyFileForDocument:document];
    if (ready != nil) {
        completion(ready);
        return;
    }
    [self downloadLocation:[KXFiles locationForDocument:document] datacenterId:[document int32:@"dc_id"] key:[KXFiles keyForDocument:document] progress:nil completion:^(NSData *data) {
        completion(data != nil ? [self readyFileForDocument:document] : nil);
    }];
}

@end
