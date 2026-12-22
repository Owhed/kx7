#import "KXPeers.h"

#import "KXTL.h"
#import "KXStore.h"
#import "KXAccount.h"

@implementation KXPeers

+ (NSString *)nameOfUser:(KXTLObject *)user {
    if (user == nil) {
        return @"";
    }
    if ([user flag:@"deleted"]) {
        return @"Удалённый аккаунт";
    }
    NSString *first = [user string:@"first_name"] ?: @"";
    NSString *last = [user string:@"last_name"] ?: @"";
    NSString *name = [[NSString stringWithFormat:@"%@ %@", first, last] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (name.length == 0) {
        name = [user string:@"username"] ?: [user string:@"phone"] ?: @"";
    }
    return name;
}

+ (NSString *)titleForPeer:(NSString *)peer {
    unichar kind = KXPeerKeyKind(peer);
    if (kind == 'u') {
        int64_t userId = KXPeerKeyId(peer);
        if (userId == [KXAccount shared].userId) {
            return @"Избранное";
        }
        return [self nameOfUser:[[KXStore shared] userWithId:userId]];
    }
    KXTLObject *chat = [[KXStore shared] chatForPeer:peer];
    return [chat string:@"title"] ?: @"";
}

+ (KXTLObject *)inputPeerForPeer:(NSString *)peer {
    unichar kind = KXPeerKeyKind(peer);
    int64_t peerId = KXPeerKeyId(peer);
    if (kind == 'u') {
        if (peerId == [KXAccount shared].userId) {
            return [KXTLObject objectWithPredicate:@"inputPeerSelf"];
        }
        KXTLObject *user = [[KXStore shared] userWithId:peerId];
        if (user == nil) {
            return nil;
        }
        return [KXTLObject objectWithPredicate:@"inputPeerUser" fields:@{@"user_id": @(peerId), @"access_hash": user[@"access_hash"] ?: @0}];
    } else if (kind == 'c') {
        return [KXTLObject objectWithPredicate:@"inputPeerChat" fields:@{@"chat_id": @(peerId)}];
    } else if (kind == 'h') {
        KXTLObject *channel = [[KXStore shared] chatForPeer:peer];
        return [KXTLObject objectWithPredicate:@"inputPeerChannel" fields:@{@"channel_id": @(peerId), @"access_hash": channel[@"access_hash"] ?: @0}];
    }
    return nil;
}

+ (KXTLObject *)inputUserForUserId:(int64_t)userId {
    if (userId == [KXAccount shared].userId) {
        return [KXTLObject objectWithPredicate:@"inputUserSelf"];
    }
    KXTLObject *user = [[KXStore shared] userWithId:userId];
    return [KXTLObject objectWithPredicate:@"inputUser" fields:@{@"user_id": @(userId), @"access_hash": user[@"access_hash"] ?: @0}];
}

+ (KXTLObject *)inputChannelForPeer:(NSString *)peer {
    KXTLObject *channel = [[KXStore shared] chatForPeer:peer];
    return [KXTLObject objectWithPredicate:@"inputChannel" fields:@{@"channel_id": @(KXPeerKeyId(peer)), @"access_hash": channel[@"access_hash"] ?: @0}];
}

+ (bool)isChannelBroadcast:(NSString *)peer {
    if (KXPeerKeyKind(peer) != 'h') {
        return false;
    }
    return [[[KXStore shared] chatForPeer:peer] flag:@"broadcast"];
}

+ (bool)canWriteToPeer:(NSString *)peer {
    unichar kind = KXPeerKeyKind(peer);
    if (kind == 'u') {
        KXTLObject *user = [[KXStore shared] userWithId:KXPeerKeyId(peer)];
        return ![user flag:@"deleted"];
    }
    KXTLObject *chat = [[KXStore shared] chatForPeer:peer];
    if (chat == nil || [chat is:@"chatForbidden"] || [chat is:@"channelForbidden"] || [chat flag:@"left"] || [chat flag:@"deactivated"]) {
        return false;
    }
    if ([chat flag:@"broadcast"]) {
        return [chat flag:@"creator"] || chat[@"admin_rights"] != nil;
    }
    return true;
}

+ (NSString *)documentDescription:(KXTLObject *)document {
    if (![document is:@"document"]) {
        return @"Файл";
    }
    for (KXTLObject *attribute in [document array:@"attributes"]) {
        if ([attribute is:@"documentAttributeSticker"]) {
            NSString *alt = [attribute string:@"alt"];
            return alt.length > 0 ? [alt stringByAppendingString:@" Стикер"] : @"Стикер";
        }
        if ([attribute is:@"documentAttributeAudio"]) {
            if ([attribute flag:@"voice"]) {
                return @"Голосовое сообщение";
            }
            NSString *title = [attribute string:@"title"];
            NSString *performer = [attribute string:@"performer"];
            if (title.length > 0) {
                return performer.length > 0 ? [NSString stringWithFormat:@"🎵 %@ — %@", performer, title] : [@"🎵 " stringByAppendingString:title];
            }
            return @"Аудио";
        }
        if ([attribute is:@"documentAttributeVideo"]) {
            return [attribute flag:@"round_message"] ? @"Видеосообщение" : @"Видео";
        }
        if ([attribute is:@"documentAttributeAnimated"]) {
            return @"GIF";
        }
    }
    for (KXTLObject *attribute in [document array:@"attributes"]) {
        if ([attribute is:@"documentAttributeFilename"]) {
            return [attribute string:@"file_name"] ?: @"Файл";
        }
    }
    return @"Файл";
}

+ (NSString *)mediaDescription:(KXTLObject *)media {
    if (media == nil || [media is:@"messageMediaEmpty"]) {
        return nil;
    }
    if ([media is:@"messageMediaPhoto"]) {
        return @"Фото";
    } else if ([media is:@"messageMediaDocument"]) {
        return [self documentDescription:[media object:@"document"]];
    } else if ([media is:@"messageMediaGeo"] || [media is:@"messageMediaVenue"] || [media is:@"messageMediaGeoLive"]) {
        return @"Геопозиция";
    } else if ([media is:@"messageMediaContact"]) {
        return @"Контакт";
    } else if ([media is:@"messageMediaPoll"]) {
        return @"Опрос";
    } else if ([media is:@"messageMediaWebPage"]) {
        return nil;
    } else if ([media is:@"messageMediaDice"]) {
        return [media string:@"emoticon"];
    } else if ([media is:@"messageMediaGame"]) {
        return @"Игра";
    } else if ([media is:@"messageMediaInvoice"]) {
        return @"Счёт";
    } else if ([media is:@"messageMediaStory"]) {
        return @"История";
    }
    return @"Вложение";
}

+ (NSString *)previewTextForMessage:(KXTLObject *)message {
    if (message == nil) {
        return @"";
    }
    if ([message is:@"messageService"]) {
        return [self serviceTextForMessage:message];
    }
    NSString *text = [message string:@"message"] ?: @"";
    NSString *media = [self mediaDescription:[message object:@"media"]];
    if (media != nil) {
        return text.length > 0 ? [NSString stringWithFormat:@"%@, %@", media, text] : media;
    }
    return text;
}

+ (NSString *)nameForPeerObject:(KXTLObject *)peer {
    NSString *key = KXPeerKeyFromPeer(peer);
    return key != nil ? [self titleForPeer:key] : @"";
}

+ (NSString *)serviceTextForMessage:(KXTLObject *)message {
    KXTLObject *action = [message object:@"action"];
    NSString *who = [self nameForPeerObject:[message object:@"from_id"]];
    if (who.length == 0) {
        who = [self nameForPeerObject:[message object:@"peer_id"]];
    }
    NSString *p = action.predicate ?: @"";
    if ([p isEqualToString:@"messageActionChatCreate"]) {
        return [NSString stringWithFormat:@"%@ создал(а) группу «%@»", who, [action string:@"title"] ?: @""];
    } else if ([p isEqualToString:@"messageActionChannelCreate"]) {
        return [NSString stringWithFormat:@"Канал «%@» создан", [action string:@"title"] ?: @""];
    } else if ([p isEqualToString:@"messageActionChatEditTitle"]) {
        return [NSString stringWithFormat:@"%@ изменил(а) название на «%@»", who, [action string:@"title"] ?: @""];
    } else if ([p isEqualToString:@"messageActionChatEditPhoto"]) {
        return [NSString stringWithFormat:@"%@ изменил(а) фото группы", who];
    } else if ([p isEqualToString:@"messageActionChatDeletePhoto"]) {
        return [NSString stringWithFormat:@"%@ удалил(а) фото группы", who];
    } else if ([p isEqualToString:@"messageActionChatAddUser"]) {
        NSMutableArray *names = [[NSMutableArray alloc] init];
        for (NSNumber *userId in [action array:@"users"]) {
            [names addObject:[self nameOfUser:[[KXStore shared] userWithId:[userId longLongValue]]]];
        }
        return [NSString stringWithFormat:@"%@ добавил(а) %@", who, [names componentsJoinedByString:@", "]];
    } else if ([p isEqualToString:@"messageActionChatDeleteUser"]) {
        NSString *name = [self nameOfUser:[[KXStore shared] userWithId:[action int64:@"user_id"]]];
        return [name isEqualToString:who] ? [NSString stringWithFormat:@"%@ покинул(а) группу", who] : [NSString stringWithFormat:@"%@ удалил(а) %@", who, name];
    } else if ([p isEqualToString:@"messageActionChatJoinedByLink"] || [p isEqualToString:@"messageActionChatJoinedByRequest"]) {
        return [NSString stringWithFormat:@"%@ присоединился(-ась) по ссылке", who];
    } else if ([p isEqualToString:@"messageActionPinMessage"]) {
        return [NSString stringWithFormat:@"%@ закрепил(а) сообщение", who];
    } else if ([p isEqualToString:@"messageActionHistoryClear"]) {
        return @"История очищена";
    } else if ([p isEqualToString:@"messageActionPhoneCall"]) {
        bool video = [action flag:@"video"];
        NSString *kind = video ? @"видеозвонок" : @"звонок";
        if ([[action object:@"reason"] is:@"phoneCallDiscardReasonMissed"]) {
            return [message flag:@"out"] ? [NSString stringWithFormat:@"Отменённый %@", kind] : [NSString stringWithFormat:@"Пропущенный %@", kind];
        }
        if ([[action object:@"reason"] is:@"phoneCallDiscardReasonBusy"]) {
            return [NSString stringWithFormat:@"Отклонённый %@", kind];
        }
        NSString *title = [NSString stringWithFormat:@"%@ %@", [message flag:@"out"] ? @"Исходящий" : @"Входящий", kind];
        int32_t duration = [action int32:@"duration"];
        return duration > 0 ? [NSString stringWithFormat:@"%@ (%d:%02d)", title, duration / 60, duration % 60] : title;
    } else if ([p isEqualToString:@"messageActionContactSignUp"]) {
        return [NSString stringWithFormat:@"%@ теперь в Telegram", who];
    } else if ([p isEqualToString:@"messageActionScreenshotTaken"]) {
        return [NSString stringWithFormat:@"%@ сделал(а) снимок экрана", who];
    } else if ([p isEqualToString:@"messageActionChatMigrateTo"] || [p isEqualToString:@"messageActionChannelMigrateFrom"]) {
        return @"Группа стала супергруппой";
    } else if ([p isEqualToString:@"messageActionGroupCall"]) {
        return @"Видеочат";
    }
    return @"Служебное сообщение";
}

+ (NSString *)senderNameOfMessage:(KXTLObject *)message {
    NSString *peer = KXPeerKeyFromPeer([message object:@"peer_id"]);
    if (KXPeerKeyKind(peer) == 'u' || [message flag:@"post"]) {
        return nil;
    }
    if ([message flag:@"out"]) {
        return @"Вы";
    }
    KXTLObject *from = [message object:@"from_id"];
    if (from == nil) {
        return nil;
    }
    NSString *key = KXPeerKeyFromPeer(from);
    if (KXPeerKeyKind(key) == 'u') {
        KXTLObject *user = [[KXStore shared] userWithId:KXPeerKeyId(key)];
        NSString *first = [user string:@"first_name"];
        return first.length > 0 ? first : [self nameOfUser:user];
    }
    return [self titleForPeer:key];
}

+ (NSString *)statusTextForPeer:(NSString *)peer {
    unichar kind = KXPeerKeyKind(peer);
    if (kind == 'u') {
        KXTLObject *user = [[KXStore shared] userWithId:KXPeerKeyId(peer)];
        if ([user flag:@"bot"]) {
            return @"бот";
        }
        if (KXPeerKeyId(peer) == 777000) {
            return @"уведомления";
        }
        KXTLObject *status = [user object:@"status"];
        if ([status is:@"userStatusOnline"]) {
            return @"в сети";
        } else if ([status is:@"userStatusOffline"]) {
            int32_t wasOnline = [status int32:@"was_online"];
            return [NSString stringWithFormat:@"был(а) %@", [self lastSeenString:wasOnline]];
        } else if ([status is:@"userStatusRecently"]) {
            return @"был(а) недавно";
        } else if ([status is:@"userStatusLastWeek"]) {
            return @"был(а) на этой неделе";
        } else if ([status is:@"userStatusLastMonth"]) {
            return @"был(а) в этом месяце";
        }
        return @"был(а) давно";
    }
    KXTLObject *chat = [[KXStore shared] chatForPeer:peer];
    int32_t count = [chat int32:@"participants_count"];
    if (count > 0) {
        return [NSString stringWithFormat:@"%d %@", count, [chat flag:@"broadcast"] ? @"подписчиков" : @"участников"];
    }
    return [chat flag:@"broadcast"] ? @"канал" : @"группа";
}

+ (NSString *)lastSeenString:(int32_t)date {
    NSDate *value = [NSDate dateWithTimeIntervalSince1970:date];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *now = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]];
    NSDateComponents *then = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:value];
    if (now.year == then.year && now.month == then.month && now.day == then.day) {
        return [@"в " stringByAppendingString:[self timeString:date]];
    }
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.dateFormat = @"dd.MM.yy в HH:mm";
    return [formatter stringFromDate:value];
}

+ (NSString *)timeString:(int32_t)date {
    static NSDateFormatter *formatter = nil;
    if (formatter == nil) {
        formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"HH:mm";
    }
    return [formatter stringFromDate:[NSDate dateWithTimeIntervalSince1970:date]];
}

+ (NSString *)shortDateString:(int32_t)date {
    static NSDateFormatter *dayFormatter = nil;
    if (dayFormatter == nil) {
        dayFormatter = [[NSDateFormatter alloc] init];
        dayFormatter.dateFormat = @"dd.MM.yy";
    }
    NSDate *value = [NSDate dateWithTimeIntervalSince1970:date];
    NSCalendar *calendar = [NSCalendar currentCalendar];
    NSDateComponents *now = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:[NSDate date]];
    NSDateComponents *then = [calendar components:NSYearCalendarUnit | NSMonthCalendarUnit | NSDayCalendarUnit fromDate:value];
    if (now.year == then.year && now.month == then.month && now.day == then.day) {
        return [self timeString:date];
    }
    NSTimeInterval age = [[NSDate date] timeIntervalSinceDate:value];
    if (age < 6 * 24 * 3600) {
        static NSArray *days = nil;
        if (days == nil) {
            days = @[@"", @"вс", @"пн", @"вт", @"ср", @"чт", @"пт", @"сб"];
        }
        NSInteger weekday = [[calendar components:NSWeekdayCalendarUnit fromDate:value] weekday];
        return weekday >= 1 && weekday <= 7 ? days[(NSUInteger)weekday] : [dayFormatter stringFromDate:value];
    }
    return [dayFormatter stringFromDate:value];
}

@end
