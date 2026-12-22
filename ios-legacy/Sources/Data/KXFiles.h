#import <UIKit/UIKit.h>

@class KXTLObject;

UIImage *KXImageFromWebP(NSData *data);

// Downloads (upload.getFile in 128 KB parts, from the file's datacenter), uploads, the disk cache in
// Library/Caches/kx7 and decoded pictures in memory. Completions run on the main thread.
@interface KXFiles : NSObject

+ (instancetype)shared;

- (NSData *)cachedDataForKey:(NSString *)key;
- (NSString *)cachedPathForKey:(NSString *)key;
- (void)storeData:(NSData *)data forKey:(NSString *)key;
- (void)clearCache;

- (void)downloadLocation:(KXTLObject *)location datacenterId:(NSInteger)datacenterId key:(NSString *)key progress:(void (^)(float progress))progress completion:(void (^)(NSData *data))completion;
- (void)cancelDownloadForKey:(NSString *)key;
- (bool)isDownloadingKey:(NSString *)key;

// Downloads a document and gives a file with its real name and extension (what the system players need)
- (void)fileForDocument:(KXTLObject *)document completion:(void (^)(NSString *path))completion;
- (NSString *)readyFileForDocument:(KXTLObject *)document; // nil until downloaded

- (void)uploadData:(NSData *)data name:(NSString *)name completion:(void (^)(KXTLObject *inputFile))completion;

// Pictures: decoded off the main thread, kept in memory
- (UIImage *)memoryImageForKey:(NSString *)key;
- (void)imageForKey:(NSString *)key location:(KXTLObject *)location datacenterId:(NSInteger)datacenterId completion:(void (^)(UIImage *image))completion;

// Avatars: round, of the given side in points; a coloured circle with initials until the photo is there
- (UIImage *)avatarForPeer:(NSString *)peer side:(CGFloat)side completion:(void (^)(UIImage *image))completion;

// Photos and documents
+ (KXTLObject *)bestSizeOfPhoto:(KXTLObject *)photo maxSide:(int)maxSide;
+ (NSString *)keyForPhoto:(KXTLObject *)photo size:(KXTLObject *)size;
+ (KXTLObject *)locationForPhoto:(KXTLObject *)photo size:(KXTLObject *)size;
+ (UIImage *)strippedThumbnailOfPhoto:(KXTLObject *)photo;
+ (UIImage *)imageFromStrippedBytes:(NSData *)bytes;
+ (NSString *)fileNameOfDocument:(KXTLObject *)document;
+ (NSString *)keyForDocument:(KXTLObject *)document;
+ (KXTLObject *)locationForDocument:(KXTLObject *)document;
+ (NSString *)sizeString:(int64_t)size;
+ (KXTLObject *)videoAttributeOfDocument:(KXTLObject *)document;
+ (KXTLObject *)thumbnailLocationOfDocument:(KXTLObject *)document key:(NSString **)key maxSide:(int)maxSide;
+ (UIImage *)strippedThumbnailOfDocument:(KXTLObject *)document;

@end
