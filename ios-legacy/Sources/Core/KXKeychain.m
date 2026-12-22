#import "KXKeychain.h"

@implementation KXKeychain {
    NSString *_path;
    NSMutableDictionary *_groups; // group -> key -> NSData (archived)
    dispatch_queue_t _queue;
}

- (instancetype)initWithPath:(NSString *)path {
    self = [super init];
    if (self != nil) {
        _path = path;
        _queue = dispatch_queue_create("kx7.keychain", DISPATCH_QUEUE_SERIAL);
        NSDictionary *stored = [NSDictionary dictionaryWithContentsOfFile:path];
        _groups = [[NSMutableDictionary alloc] init];
        [stored enumerateKeysAndObjectsUsingBlock:^(NSString *group, NSDictionary *values, __unused BOOL *stop) {
            if ([values isKindOfClass:[NSDictionary class]]) {
                self->_groups[group] = [values mutableCopy];
            }
        }];
    }
    return self;
}

- (void)save {
    // called on _queue
    NSDictionary *snapshot = [_groups copy];
    [snapshot writeToFile:_path atomically:true];
}

- (void)setObject:(id)object forKey:(NSString *)aKey group:(NSString *)group {
    if (object == nil) {
        [self removeObjectForKey:aKey group:group];
        return;
    }
    NSData *data = nil;
    @try {
        data = [NSKeyedArchiver archivedDataWithRootObject:object];
    } @catch (NSException *e) {
        NSLog(@"[kx7] keychain: cannot archive %@: %@", aKey, e);
        return;
    }
    dispatch_sync(_queue, ^{
        NSMutableDictionary *values = self->_groups[group];
        if (values == nil) {
            values = [[NSMutableDictionary alloc] init];
            self->_groups[group] = values;
        }
        values[aKey] = data;
        [self save];
    });
}

- (id)objectForKey:(NSString *)aKey group:(NSString *)group {
    __block NSData *data = nil;
    dispatch_sync(_queue, ^{
        data = self->_groups[group][aKey];
    });
    if (data == nil) {
        return nil;
    }
    @try {
        return [NSKeyedUnarchiver unarchiveObjectWithData:data];
    } @catch (NSException *e) {
        return nil;
    }
}

- (NSDictionary *)dictionaryForKey:(NSString *)aKey group:(NSString *)group {
    id value = [self objectForKey:aKey group:group];
    return [value isKindOfClass:[NSDictionary class]] ? value : nil;
}

- (NSNumber *)numberForKey:(NSString *)aKey group:(NSString *)group {
    id value = [self objectForKey:aKey group:group];
    return [value isKindOfClass:[NSNumber class]] ? value : nil;
}

- (void)removeObjectForKey:(NSString *)aKey group:(NSString *)group {
    dispatch_sync(_queue, ^{
        [self->_groups[group] removeObjectForKey:aKey];
        [self save];
    });
}

- (void)removeAll {
    dispatch_sync(_queue, ^{
        [self->_groups removeAllObjects];
        [[NSFileManager defaultManager] removeItemAtPath:self->_path error:nil];
    });
}

@end
