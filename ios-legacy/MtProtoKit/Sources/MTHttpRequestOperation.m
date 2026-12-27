#import <MtProtoKit/MTHttpRequestOperation.h>

#import <MtProtoKit/MTDisposable.h>
#import <MtProtoKit/MTSignal.h>

@implementation MTHttpResponse

- (instancetype)initWithHeaders:(NSDictionary *)headers data:(NSData *)data {
    self = [super init];
    if (self != nil) {
        _headers = headers;
        _data = data;
    }
    return self;
}

@end

// kx7 iOS 6: NSURLConnection instead of NSURLSession (iOS 7). The connection runs on its own run loop thread.
@interface MTHttpConnectionDelegate : NSObject <NSURLConnectionDataDelegate>

- (instancetype)initWithSubscriber:(MTSubscriber *)subscriber;

@end

@implementation MTHttpConnectionDelegate {
    MTSubscriber *_subscriber;
    NSHTTPURLResponse *_response;
    NSMutableData *_data;
}

- (instancetype)initWithSubscriber:(MTSubscriber *)subscriber {
    self = [super init];
    if (self != nil) {
        _subscriber = subscriber;
        _data = [[NSMutableData alloc] init];
    }
    return self;
}

- (void)connection:(NSURLConnection *)__unused connection didReceiveResponse:(NSURLResponse *)response {
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        _response = (NSHTTPURLResponse *)response;
    }
    [_data setLength:0];
}

- (void)connection:(NSURLConnection *)__unused connection didReceiveData:(NSData *)data {
    [_data appendData:data];
}

- (void)connection:(NSURLConnection *)__unused connection didFailWithError:(NSError *)error {
    [_subscriber putError:error];
    _subscriber = nil;
}

- (void)connectionDidFinishLoading:(NSURLConnection *)__unused connection {
    if (_response != nil) {
        [_subscriber putNext:[[MTHttpResponse alloc] initWithHeaders:_response.allHeaderFields data:_data]];
        [_subscriber putCompletion];
    } else {
        [_subscriber putError:nil];
    }
    _subscriber = nil;
}

@end

@implementation MTHttpRequestOperation

+ (NSThread *)networkThread {
    static NSThread *thread = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        thread = [[NSThread alloc] initWithTarget:self selector:@selector(networkThreadMain:) object:nil];
        thread.name = @"kx7.http";
        [thread start];
    });
    return thread;
}

+ (void)networkThreadMain:(id)__unused object {
    @autoreleasepool {
        NSRunLoop *runLoop = [NSRunLoop currentRunLoop];
        [runLoop addPort:[NSMachPort port] forMode:NSDefaultRunLoopMode];
        while (true) {
            @autoreleasepool {
                [runLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate distantFuture]];
            }
        }
    }
}

+ (void)startConnection:(NSURLConnection *)connection {
    [connection scheduleInRunLoop:[NSRunLoop currentRunLoop] forMode:NSDefaultRunLoopMode];
    [connection start];
}

+ (void)cancelConnection:(NSURLConnection *)connection {
    [connection cancel];
}

+ (MTSignal *)dataForHttpUrl:(NSURL *)url {
    return [self dataForHttpUrl:url headers:nil];
}

+ (MTSignal *)dataForHttpUrl:(NSURL *)url headers:(NSDictionary *)headers {
    return [[MTSignal alloc] initWithGenerator:^id<MTDisposable>(MTSubscriber *subscriber) {
        NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30.0];
        [headers enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSString *value, __unused BOOL *stop) {
            [request setValue:value forHTTPHeaderField:key];
        }];

        MTHttpConnectionDelegate *delegate = [[MTHttpConnectionDelegate alloc] initWithSubscriber:subscriber];
        NSURLConnection *connection = [[NSURLConnection alloc] initWithRequest:request delegate:delegate startImmediately:false];
        [self performSelector:@selector(startConnection:) onThread:[self networkThread] withObject:connection waitUntilDone:false];

        return [[MTBlockDisposable alloc] initWithBlock:^{
            [self performSelector:@selector(cancelConnection:) onThread:[self networkThread] withObject:connection waitUntilDone:false];
        }];
    }];
}

@end
