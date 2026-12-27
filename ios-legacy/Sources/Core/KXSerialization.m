#import "KXSerialization.h"

#import <MtProtoKit/MTDatacenterAddress.h>
#import "KXTL.h"

@implementation KXSerialization

- (NSUInteger)currentLayer {
    return KX_TL_LAYER;
}

- (id)parseMessage:(NSData *)data {
    return [KXTL parseBoxed:data];
}

- (MTExportAuthorizationResponseParser)exportAuthorization:(int32_t)datacenterId data:(__autoreleasing NSData **)data {
    KXTLResponseParser parser = nil;
    *data = [KXTL function:@"auth.exportAuthorization" args:@{@"dc_id": @(datacenterId)} parser:&parser];
    return ^MTExportedAuthorizationData *(NSData *response) {
        KXTLObject *result = parser(response);
        if (![result isKindOfClass:[KXTLObject class]] || ![result is:@"auth.exportedAuthorization"]) {
            return nil;
        }
        return [[MTExportedAuthorizationData alloc] initWithAuthorizationBytes:result[@"bytes"] authorizationId:[result int64:@"id"]];
    };
}

- (NSData *)importAuthorization:(int64_t)authId bytes:(NSData *)bytes {
    return [KXTL function:@"auth.importAuthorization" args:@{@"id": @(authId), @"bytes": bytes ?: [NSData data]} parser:NULL];
}

- (MTRequestDatacenterAddressListParser)requestDatacenterAddressWithData:(__autoreleasing NSData **)data {
    KXTLResponseParser parser = nil;
    *data = [KXTL function:@"help.getConfig" args:nil parser:&parser];
    return ^MTDatacenterAddressListData *(NSData *response) {
        KXTLObject *config = parser(response);
        if (![config isKindOfClass:[KXTLObject class]] || ![config is:@"config"]) {
            return nil;
        }
        NSMutableDictionary *addresses = [[NSMutableDictionary alloc] init];
        for (KXTLObject *option in [config array:@"dc_options"]) {
            NSNumber *dcId = option[@"id"];
            NSMutableArray *list = addresses[dcId];
            if (list == nil) {
                list = [[NSMutableArray alloc] init];
                addresses[dcId] = list;
            }
            MTDatacenterAddress *address = [[MTDatacenterAddress alloc] initWithIp:[option string:@"ip_address"] port:(uint16_t)[option int32:@"port"] preferForMedia:[option flag:@"media_only"] restrictToTcp:[option flag:@"tcpo_only"] cdn:[option flag:@"cdn"] preferForProxy:[option flag:@"static"] secret:option[@"secret"]];
            [list addObject:address];
        }
        return [[MTDatacenterAddressListData alloc] initWithAddressList:addresses];
    };
}

- (MTRequestNoopParser)requestNoop:(__autoreleasing NSData **)data {
    KXTLResponseParser parser = nil;
    // help.test is not in the public schema; help.getNearestDc is as cheap
    *data = [KXTL function:@"help.getNearestDc" args:nil parser:&parser];
    return ^id(NSData *response) {
        return parser(response) != nil ? @true : nil;
    };
}

@end
