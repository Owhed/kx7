#import <Foundation/Foundation.h>

// kx7 iOS 6: Telegram's TL objects without generated classes. The schema (Resources/scheme.tl, the same file the
// main app is generated from) is read at run time; an object is a constructor name plus its fields by their schema
// names (snake_case), so a new layer only needs the new scheme.tl and KX_TL_LAYER.
//
// Values: int, long, double -> NSNumber; string -> NSString; bytes, int128, int256 -> NSData; Bool, true -> NSNumber
// (BOOL); Vector<T> -> NSArray; any other type -> KXTLObject. Flags fields ("flags", "flags2") are filled in when
// serializing from which optional fields are present, and kept when parsing.

#define KX_TL_LAYER 236

@class KXTLCombinator;

@interface KXTLObject : NSObject

@property (nonatomic, strong, readonly) NSString *predicate;
@property (nonatomic, strong, readonly) NSDictionary *fields;

+ (instancetype)objectWithPredicate:(NSString *)predicate fields:(NSDictionary *)fields;
+ (instancetype)objectWithPredicate:(NSString *)predicate;

- (id)objectForKeyedSubscript:(NSString *)key;
- (bool)is:(NSString *)predicate;
- (int32_t)int32:(NSString *)key;
- (int64_t)int64:(NSString *)key;
- (bool)flag:(NSString *)key;
- (NSString *)string:(NSString *)key;
- (NSArray *)array:(NSString *)key;
- (KXTLObject *)object:(NSString *)key;

// The type the object's constructor belongs to, e.g. "Message", "messages.Dialogs".
- (NSString *)type;

// The same object with some fields changed (nil values in `changes` are given as NSNull and remove the field).
- (KXTLObject *)withFields:(NSDictionary *)changes;

// TL bytes of the object (boxed), and back; used to keep objects in the database.
- (NSData *)serialize;
+ (KXTLObject *)parse:(NSData *)data;

@end

typedef id (^KXTLResponseParser)(NSData *data);

@interface KXTL : NSObject

// Serializes a function call, e.g. [KXTL function:@"messages.getDialogs" args:@{...} parser:&parser].
// Returns nil (and logs) when the function or a required argument is unknown.
+ (NSData *)function:(NSString *)name args:(NSDictionary *)args parser:(KXTLResponseParser *)parser;

// A boxed object of any type from TL bytes (nil when the bytes do not parse).
+ (id)parseBoxed:(NSData *)data;

+ (bool)hasFunction:(NSString *)name;

@end
