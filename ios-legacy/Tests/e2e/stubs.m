#import <Foundation/Foundation.h>
#import <MtProtoKit/MTSignal.h>
@interface MTConnectionProbing : NSObject
@end
@implementation MTConnectionProbing
+ (MTSignal *)probeProxyWithContext:(id)context datacenterId:(NSInteger)datacenterId settings:(id)settings { return [MTSignal never]; }
@end
@interface MTHttpRequestOperation : NSObject
@end
@implementation MTHttpRequestOperation
+ (MTSignal *)dataForHttpUrl:(NSURL *)url { return [MTSignal never]; }
+ (MTSignal *)dataForHttpUrl:(NSURL *)url headers:(NSDictionary *)headers { return [MTSignal never]; }
@end
