#import "KXTL.h"

#import <MtProtoKit/MTGzip.h>

// --- schema model

typedef NS_ENUM(NSInteger, KXTLKind) {
    KXTLKindInt,
    KXTLKindLong,
    KXTLKindDouble,
    KXTLKindString,
    KXTLKindBytes,
    KXTLKindInt128,
    KXTLKindInt256,
    KXTLKindBool,
    KXTLKindTrue,
    KXTLKindFlags,
    KXTLKindVector,
    KXTLKindGeneric, // X and !X of invokeWithLayer and the like
    KXTLKindObject
};

static const uint32_t KXTLVectorId = 0x1cb5c415;
static const uint32_t KXTLBoolTrueId = 0x997275b5;
static const uint32_t KXTLBoolFalseId = 0xbc799737;
static const uint32_t KXTLGzipPackedId = 0x3072cfa1;

@interface KXTLType : NSObject {
    @public
    KXTLKind _kind;
    KXTLType *_inner;
    NSString *_name;
}
@end

@implementation KXTLType
@end

@interface KXTLParam : NSObject {
    @public
    NSString *_name;
    KXTLType *_type;
    NSString *_flagField;
    int _flagBit;
}
@end

@implementation KXTLParam
@end

@interface KXTLCombinator : NSObject {
    @public
    uint32_t _cid;
    NSString *_predicate;
    NSString *_resultTypeName;
    KXTLType *_resultType;
    NSArray *_params;
    bool _isFunction;
}
@end

@implementation KXTLCombinator
@end

@interface KXTLSchema : NSObject {
    @public
    NSDictionary *_constructorsById;
    NSDictionary *_constructorsByName;
    NSDictionary *_functionsByName;
}
+ (KXTLSchema *)shared;
@end

static KXTLType *KXTLParseType(NSString *string, NSSet *genericNames) {
    KXTLType *type = [[KXTLType alloc] init];
    static NSDictionary *primitives = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        primitives = @{
            @"int": @(KXTLKindInt), @"long": @(KXTLKindLong), @"double": @(KXTLKindDouble),
            @"string": @(KXTLKindString), @"bytes": @(KXTLKindBytes), @"int128": @(KXTLKindInt128),
            @"int256": @(KXTLKindInt256), @"Bool": @(KXTLKindBool), @"true": @(KXTLKindTrue), @"#": @(KXTLKindFlags)
        };
    });
    NSNumber *primitive = primitives[string];
    if (primitive != nil) {
        type->_kind = (KXTLKind)[primitive integerValue];
    } else if (([string hasPrefix:@"Vector<"] || [string hasPrefix:@"vector<"]) && [string hasSuffix:@">"]) {
        type->_kind = KXTLKindVector;
        type->_inner = KXTLParseType([string substringWithRange:NSMakeRange(7, string.length - 8)], genericNames);
    } else if ([string hasPrefix:@"!"] || [genericNames containsObject:string]) {
        type->_kind = KXTLKindGeneric;
    } else {
        type->_kind = KXTLKindObject;
    }
    type->_name = string;
    return type;
}

@implementation KXTLSchema

+ (KXTLSchema *)shared {
    static KXTLSchema *schema = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        schema = [[KXTLSchema alloc] init];
    });
    return schema;
}

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"scheme" ofType:@"tl"];
        if (path == nil) {
            // host tests
            path = [[[NSProcessInfo processInfo] environment] objectForKey:@"KX_TL_SCHEME"];
        }
        NSString *text = path != nil ? [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] : nil;
        NSMutableDictionary *byId = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *byName = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *functions = [[NSMutableDictionary alloc] init];
        bool inFunctions = false;
        for (NSString *rawLine in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
            @autoreleasepool {
                NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                if (line.length == 0 || [line hasPrefix:@"//"]) {
                    continue;
                }
                if ([line hasPrefix:@"---"]) {
                    inFunctions = [line rangeOfString:@"functions"].location != NSNotFound;
                    continue;
                }
                KXTLCombinator *combinator = [self parseLine:line];
                if (combinator == nil) {
                    continue;
                }
                combinator->_isFunction = inFunctions;
                if (inFunctions) {
                    functions[combinator->_predicate] = combinator;
                } else {
                    byId[@(combinator->_cid)] = combinator;
                    byName[combinator->_predicate] = combinator;
                }
            }
        }
        _constructorsById = byId;
        _constructorsByName = byName;
        _functionsByName = functions;
        NSLog(@"[kx7] TL schema: %d constructors, %d functions", (int)byId.count, (int)functions.count);
    }
    return self;
}

- (KXTLCombinator *)parseLine:(NSString *)line {
    if ([line hasSuffix:@";"]) {
        line = [line substringToIndex:line.length - 1];
    }
    NSRange equals = [line rangeOfString:@" = " options:NSBackwardsSearch];
    if (equals.location == NSNotFound) {
        return nil;
    }
    NSString *left = [line substringToIndex:equals.location];
    NSString *result = [[line substringFromIndex:NSMaxRange(equals)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSArray *tokens = [left componentsSeparatedByString:@" "];
    if (tokens.count == 0) {
        return nil;
    }
    NSString *head = tokens[0];
    NSRange hash = [head rangeOfString:@"#"];
    if (hash.location == NSNotFound) {
        return nil;
    }
    NSString *predicate = [head substringToIndex:hash.location];
    if ([predicate isEqualToString:@"vector"]) {
        return nil;
    }
    KXTLCombinator *combinator = [[KXTLCombinator alloc] init];
    combinator->_cid = (uint32_t)strtoul([[head substringFromIndex:hash.location + 1] UTF8String], NULL, 16);
    combinator->_predicate = predicate;
    NSMutableSet *genericNames = [[NSMutableSet alloc] init];
    NSMutableArray *params = [[NSMutableArray alloc] init];
    for (NSUInteger i = 1; i < tokens.count; i++) {
        NSString *token = tokens[i];
        if (token.length == 0) {
            continue;
        }
        if ([token hasPrefix:@"{"]) {
            NSRange colon = [token rangeOfString:@":"];
            if (colon.location != NSNotFound) {
                [genericNames addObject:[token substringWithRange:NSMakeRange(1, colon.location - 1)]];
            }
            continue;
        }
        NSRange colon = [token rangeOfString:@":"];
        if (colon.location == NSNotFound) {
            continue;
        }
        KXTLParam *param = [[KXTLParam alloc] init];
        param->_name = [token substringToIndex:colon.location];
        NSString *typeString = [token substringFromIndex:colon.location + 1];
        NSRange question = [typeString rangeOfString:@"?"];
        if (question.location != NSNotFound) {
            NSString *condition = [typeString substringToIndex:question.location];
            NSRange dot = [condition rangeOfString:@"."];
            if (dot.location != NSNotFound) {
                param->_flagField = [condition substringToIndex:dot.location];
                param->_flagBit = [[condition substringFromIndex:dot.location + 1] intValue];
            }
            typeString = [typeString substringFromIndex:question.location + 1];
        }
        param->_type = KXTLParseType(typeString, genericNames);
        [params addObject:param];
    }
    combinator->_params = params;
    combinator->_resultTypeName = result;
    combinator->_resultType = KXTLParseType(result, genericNames);
    return combinator;
}

@end

// --- reading

typedef struct {
    const uint8_t *bytes;
    NSUInteger length;
    NSUInteger offset;
    bool failed;
} KXTLReader;

static inline bool KXTLReaderHas(KXTLReader *reader, NSUInteger count) {
    if (reader->failed || reader->offset + count > reader->length) {
        reader->failed = true;
        return false;
    }
    return true;
}

static inline int32_t KXTLReadInt32(KXTLReader *reader) {
    if (!KXTLReaderHas(reader, 4)) {
        return 0;
    }
    int32_t value;
    memcpy(&value, reader->bytes + reader->offset, 4);
    reader->offset += 4;
    return value;
}

static inline int64_t KXTLReadInt64(KXTLReader *reader) {
    if (!KXTLReaderHas(reader, 8)) {
        return 0;
    }
    int64_t value;
    memcpy(&value, reader->bytes + reader->offset, 8);
    reader->offset += 8;
    return value;
}

static NSData *KXTLReadRaw(KXTLReader *reader, NSUInteger count) {
    if (!KXTLReaderHas(reader, count)) {
        return nil;
    }
    NSData *data = [NSData dataWithBytes:reader->bytes + reader->offset length:count];
    reader->offset += count;
    return data;
}

static NSData *KXTLReadBytes(KXTLReader *reader) {
    if (!KXTLReaderHas(reader, 1)) {
        return nil;
    }
    NSUInteger length = reader->bytes[reader->offset];
    NSUInteger header = 1;
    if (length == 254) {
        if (!KXTLReaderHas(reader, 4)) {
            return nil;
        }
        length = (NSUInteger)reader->bytes[reader->offset + 1] | ((NSUInteger)reader->bytes[reader->offset + 2] << 8) | ((NSUInteger)reader->bytes[reader->offset + 3] << 16);
        header = 4;
    } else if (length == 255) {
        reader->failed = true;
        return nil;
    }
    NSUInteger total = header + length;
    NSUInteger padded = (total + 3) & ~(NSUInteger)3;
    if (!KXTLReaderHas(reader, padded)) {
        return nil;
    }
    NSData *data = [NSData dataWithBytes:reader->bytes + reader->offset + header length:length];
    reader->offset += padded;
    return data;
}

static id KXTLParseValue(KXTLReader *reader, KXTLType *type, KXTLSchema *schema);
static id KXTLParseBoxedObject(KXTLReader *reader, KXTLSchema *schema);

@interface KXTLObject () {
    @public
    KXTLCombinator *_combinator;
}
- (instancetype)initWithCombinator:(KXTLCombinator *)combinator predicate:(NSString *)predicate fields:(NSDictionary *)fields;
@end

static NSArray *KXTLParseVectorBody(KXTLReader *reader, KXTLType *inner, KXTLSchema *schema) {
    int32_t count = KXTLReadInt32(reader);
    if (reader->failed || count < 0 || (NSUInteger)count > reader->length) {
        reader->failed = true;
        return nil;
    }
    NSMutableArray *items = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)count];
    for (int32_t i = 0; i < count; i++) {
        id item = inner != nil ? KXTLParseValue(reader, inner, schema) : KXTLParseBoxedObject(reader, schema);
        if (reader->failed || item == nil) {
            reader->failed = true;
            return nil;
        }
        [items addObject:item];
    }
    return items;
}

static id KXTLParseFields(KXTLReader *reader, KXTLCombinator *combinator, KXTLSchema *schema) {
    NSMutableDictionary *fields = [[NSMutableDictionary alloc] initWithCapacity:combinator->_params.count];
    for (KXTLParam *param in combinator->_params) {
        if (param->_flagField != nil) {
            uint32_t flags = [fields[param->_flagField] unsignedIntValue];
            if ((flags & (1u << param->_flagBit)) == 0) {
                continue;
            }
        }
        id value = KXTLParseValue(reader, param->_type, schema);
        if (reader->failed || value == nil) {
            reader->failed = true;
            return nil;
        }
        fields[param->_name] = value;
    }
    return [[KXTLObject alloc] initWithCombinator:combinator predicate:combinator->_predicate fields:fields];
}

static id KXTLParseBoxedObject(KXTLReader *reader, KXTLSchema *schema) {
    uint32_t cid = (uint32_t)KXTLReadInt32(reader);
    if (reader->failed) {
        return nil;
    }
    if (cid == KXTLGzipPackedId) {
        NSData *packed = KXTLReadBytes(reader);
        NSData *unpacked = packed != nil ? [MTGzip decompress:packed] : nil;
        if (unpacked == nil) {
            reader->failed = true;
            return nil;
        }
        KXTLReader inner = { unpacked.bytes, unpacked.length, 0, false };
        id result = KXTLParseBoxedObject(&inner, schema);
        if (inner.failed) {
            reader->failed = true;
            return nil;
        }
        return result;
    }
    if (cid == KXTLVectorId) {
        return KXTLParseVectorBody(reader, nil, schema);
    }
    if (cid == KXTLBoolTrueId) {
        return @YES;
    }
    if (cid == KXTLBoolFalseId) {
        return @NO;
    }
    KXTLCombinator *combinator = schema->_constructorsById[@(cid)];
    if (combinator == nil) {
        NSLog(@"[kx7] TL: unknown constructor %08x", cid);
        reader->failed = true;
        return nil;
    }
    return KXTLParseFields(reader, combinator, schema);
}

static id KXTLParseValue(KXTLReader *reader, KXTLType *type, KXTLSchema *schema) {
    switch (type->_kind) {
        case KXTLKindInt:
        case KXTLKindFlags: {
            int32_t value = KXTLReadInt32(reader);
            return reader->failed ? nil : @(value);
        }
        case KXTLKindLong: {
            int64_t value = KXTLReadInt64(reader);
            return reader->failed ? nil : @(value);
        }
        case KXTLKindDouble: {
            int64_t raw = KXTLReadInt64(reader);
            double value;
            memcpy(&value, &raw, 8);
            return reader->failed ? nil : @(value);
        }
        case KXTLKindString: {
            NSData *data = KXTLReadBytes(reader);
            if (data == nil) {
                return nil;
            }
            NSString *string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
            return string ?: [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
        }
        case KXTLKindBytes:
            return KXTLReadBytes(reader);
        case KXTLKindInt128:
            return KXTLReadRaw(reader, 16);
        case KXTLKindInt256:
            return KXTLReadRaw(reader, 32);
        case KXTLKindBool: {
            uint32_t cid = (uint32_t)KXTLReadInt32(reader);
            if (cid == KXTLBoolTrueId) {
                return @YES;
            } else if (cid == KXTLBoolFalseId) {
                return @NO;
            }
            reader->failed = true;
            return nil;
        }
        case KXTLKindTrue:
            return @YES;
        case KXTLKindVector: {
            uint32_t cid = (uint32_t)KXTLReadInt32(reader);
            if (reader->failed || cid != KXTLVectorId) {
                reader->failed = true;
                return nil;
            }
            return KXTLParseVectorBody(reader, type->_inner, schema);
        }
        case KXTLKindGeneric:
        case KXTLKindObject:
            return KXTLParseBoxedObject(reader, schema);
    }
    return nil;
}

// --- writing

static inline void KXTLWriteInt32(NSMutableData *data, int32_t value) {
    [data appendBytes:&value length:4];
}

static inline void KXTLWriteInt64(NSMutableData *data, int64_t value) {
    [data appendBytes:&value length:8];
}

static void KXTLWriteBytes(NSMutableData *data, NSData *bytes) {
    NSUInteger length = bytes.length;
    NSUInteger header;
    if (length <= 253) {
        uint8_t l = (uint8_t)length;
        [data appendBytes:&l length:1];
        header = 1;
    } else {
        uint8_t l[4] = { 254, (uint8_t)(length & 0xff), (uint8_t)((length >> 8) & 0xff), (uint8_t)((length >> 16) & 0xff) };
        [data appendBytes:l length:4];
        header = 4;
    }
    [data appendData:bytes];
    NSUInteger total = header + length;
    NSUInteger padding = ((total + 3) & ~(NSUInteger)3) - total;
    if (padding != 0) {
        uint8_t zeros[3] = { 0, 0, 0 };
        [data appendBytes:zeros length:padding];
    }
}

static bool KXTLWriteObject(NSMutableData *data, KXTLObject *object, KXTLSchema *schema);

static bool KXTLWriteValue(NSMutableData *data, id value, KXTLType *type, KXTLSchema *schema) {
    switch (type->_kind) {
        case KXTLKindInt:
        case KXTLKindFlags:
            if (![value isKindOfClass:[NSNumber class]]) {
                return false;
            }
            KXTLWriteInt32(data, (int32_t)[value longLongValue]);
            return true;
        case KXTLKindLong:
            if (![value isKindOfClass:[NSNumber class]]) {
                return false;
            }
            KXTLWriteInt64(data, [value longLongValue]);
            return true;
        case KXTLKindDouble: {
            if (![value isKindOfClass:[NSNumber class]]) {
                return false;
            }
            double d = [value doubleValue];
            [data appendBytes:&d length:8];
            return true;
        }
        case KXTLKindString:
        case KXTLKindBytes:
            if ([value isKindOfClass:[NSString class]]) {
                KXTLWriteBytes(data, [value dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data]);
                return true;
            } else if ([value isKindOfClass:[NSData class]]) {
                KXTLWriteBytes(data, value);
                return true;
            }
            return false;
        case KXTLKindInt128:
        case KXTLKindInt256: {
            NSUInteger length = type->_kind == KXTLKindInt128 ? 16 : 32;
            if (![value isKindOfClass:[NSData class]] || [value length] != length) {
                return false;
            }
            [data appendData:value];
            return true;
        }
        case KXTLKindBool:
            KXTLWriteInt32(data, (int32_t)([value boolValue] ? KXTLBoolTrueId : KXTLBoolFalseId));
            return true;
        case KXTLKindTrue:
            return true;
        case KXTLKindVector: {
            if (![value isKindOfClass:[NSArray class]]) {
                return false;
            }
            KXTLWriteInt32(data, (int32_t)KXTLVectorId);
            KXTLWriteInt32(data, (int32_t)[value count]);
            for (id item in value) {
                if (!KXTLWriteValue(data, item, type->_inner, schema)) {
                    return false;
                }
            }
            return true;
        }
        case KXTLKindGeneric:
            if ([value isKindOfClass:[NSData class]]) {
                [data appendData:value];
                return true;
            }
            // fallthrough
        case KXTLKindObject:
            if (![value isKindOfClass:[KXTLObject class]]) {
                return false;
            }
            return KXTLWriteObject(data, value, schema);
    }
    return false;
}

static bool KXTLIsPresent(id value, KXTLParam *param) {
    if (value == nil || value == [NSNull null]) {
        return false;
    }
    if (param->_type->_kind == KXTLKindTrue) {
        return [value boolValue];
    }
    return true;
}

static bool KXTLWriteFields(NSMutableData *data, NSArray *params, NSDictionary *fields, NSString *owner, KXTLSchema *schema) {
    NSMutableDictionary *flagValues = [[NSMutableDictionary alloc] init];
    for (KXTLParam *param in params) {
        if (param->_flagField == nil) {
            continue;
        }
        // computed only from the fields present (several fields can share one bit, e.g. user.bot and
        // user.bot_info_version: the bit is set when any of them is there)
        uint32_t flags = [flagValues[param->_flagField] unsignedIntValue];
        if (KXTLIsPresent(fields[param->_name], param)) {
            flags |= (1u << param->_flagBit);
        }
        flagValues[param->_flagField] = @(flags);
    }
    for (KXTLParam *param in params) {
        if (param->_type->_kind == KXTLKindFlags) {
            KXTLWriteInt32(data, (int32_t)[flagValues[param->_name] unsignedIntValue]);
            continue;
        }
        id value = fields[param->_name];
        if (param->_flagField != nil) {
            uint32_t flags = [flagValues[param->_flagField] unsignedIntValue];
            if ((flags & (1u << param->_flagBit)) == 0 || param->_type->_kind == KXTLKindTrue) {
                continue;
            }
            if (value == nil || value == [NSNull null]) {
                NSLog(@"[kx7] TL: %@ needs %@ (its flag is set by another field)", owner, param->_name);
                return false;
            }
        } else if (value == nil || value == [NSNull null]) {
            NSLog(@"[kx7] TL: %@ needs %@", owner, param->_name);
            return false;
        }
        if (!KXTLWriteValue(data, value, param->_type, schema)) {
            NSLog(@"[kx7] TL: %@.%@ has a wrong value %@", owner, param->_name, [value class]);
            return false;
        }
    }
    return true;
}

static bool KXTLWriteObject(NSMutableData *data, KXTLObject *object, KXTLSchema *schema) {
    KXTLCombinator *combinator = object->_combinator ?: schema->_constructorsByName[object.predicate];
    if (combinator == nil) {
        NSLog(@"[kx7] TL: unknown constructor %@", object.predicate);
        return false;
    }
    KXTLWriteInt32(data, (int32_t)combinator->_cid);
    return KXTLWriteFields(data, combinator->_params, object.fields, object.predicate, schema);
}

// --- public

@implementation KXTLObject

- (instancetype)initWithCombinator:(KXTLCombinator *)combinator predicate:(NSString *)predicate fields:(NSDictionary *)fields {
    self = [super init];
    if (self != nil) {
        _combinator = combinator;
        _predicate = predicate;
        _fields = fields ?: @{};
    }
    return self;
}

+ (instancetype)objectWithPredicate:(NSString *)predicate fields:(NSDictionary *)fields {
    KXTLSchema *schema = [KXTLSchema shared];
    KXTLCombinator *combinator = schema->_constructorsByName[predicate];
    if (combinator == nil) {
        NSLog(@"[kx7] TL: no constructor %@", predicate);
    }
    return [[KXTLObject alloc] initWithCombinator:combinator predicate:predicate fields:fields];
}

+ (instancetype)objectWithPredicate:(NSString *)predicate {
    return [self objectWithPredicate:predicate fields:nil];
}

- (id)objectForKeyedSubscript:(NSString *)key {
    return _fields[key];
}

- (bool)is:(NSString *)predicate {
    return [_predicate isEqualToString:predicate];
}

- (int32_t)int32:(NSString *)key {
    return (int32_t)[_fields[key] longLongValue];
}

- (int64_t)int64:(NSString *)key {
    return [_fields[key] longLongValue];
}

- (bool)flag:(NSString *)key {
    return [_fields[key] boolValue];
}

- (NSString *)string:(NSString *)key {
    id value = _fields[key];
    return [value isKindOfClass:[NSString class]] ? value : nil;
}

- (NSArray *)array:(NSString *)key {
    id value = _fields[key];
    return [value isKindOfClass:[NSArray class]] ? value : @[];
}

- (KXTLObject *)object:(NSString *)key {
    id value = _fields[key];
    return [value isKindOfClass:[KXTLObject class]] ? value : nil;
}

- (NSString *)type {
    return _combinator != nil ? _combinator->_resultTypeName : @"";
}

- (KXTLObject *)withFields:(NSDictionary *)changes {
    NSMutableDictionary *fields = [_fields mutableCopy];
    [changes enumerateKeysAndObjectsUsingBlock:^(id key, id value, __unused BOOL *stop) {
        if (value == [NSNull null]) {
            [fields removeObjectForKey:key];
        } else {
            fields[key] = value;
        }
    }];
    return [[KXTLObject alloc] initWithCombinator:_combinator predicate:_predicate fields:fields];
}

- (NSData *)serialize {
    NSMutableData *data = [[NSMutableData alloc] init];
    if (!KXTLWriteObject(data, self, [KXTLSchema shared])) {
        return nil;
    }
    return data;
}

+ (KXTLObject *)parse:(NSData *)data {
    id result = [KXTL parseBoxed:data];
    return [result isKindOfClass:[KXTLObject class]] ? result : nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"%@%@", _predicate, _fields];
}

@end

@implementation KXTL

+ (NSData *)function:(NSString *)name args:(NSDictionary *)args parser:(KXTLResponseParser *)parser {
    KXTLSchema *schema = [KXTLSchema shared];
    KXTLCombinator *function = schema->_functionsByName[name];
    if (function == nil) {
        NSLog(@"[kx7] TL: no function %@", name);
        return nil;
    }
    NSMutableData *data = [[NSMutableData alloc] init];
    KXTLWriteInt32(data, (int32_t)function->_cid);
    if (!KXTLWriteFields(data, function->_params, args ?: @{}, name, schema)) {
        return nil;
    }
    if (parser != NULL) {
        KXTLType *resultType = function->_resultType;
        *parser = ^id(NSData *response) {
            KXTLReader reader = { response.bytes, response.length, 0, false };
            id result = KXTLParseValue(&reader, resultType, schema);
            if (reader.failed) {
                NSLog(@"[kx7] TL: could not parse the result of %@", name);
                return nil;
            }
            return result;
        };
    }
    return data;
}

+ (id)parseBoxed:(NSData *)data {
    if (data == nil) {
        return nil;
    }
    KXTLReader reader = { data.bytes, data.length, 0, false };
    id result = KXTLParseBoxedObject(&reader, [KXTLSchema shared]);
    return reader.failed ? nil : result;
}

+ (bool)hasFunction:(NSString *)name {
    return [KXTLSchema shared]->_functionsByName[name] != nil;
}

@end
