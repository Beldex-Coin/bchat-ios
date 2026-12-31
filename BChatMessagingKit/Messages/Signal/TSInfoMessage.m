//
//  Copyright (c) 2019 Open Whisper Systems. All rights reserved.
//

#import "TSInfoMessage.h"
#import "TSContactThread.h"
#import "SSKEnvironment.h"
#import <YapDatabase/YapDatabaseConnection.h>
#import <BChatUtilitiesKit/BChatUtilitiesKit.h>

NS_ASSUME_NONNULL_BEGIN

NSUInteger TSInfoMessageSchemaVersion = 1;

@interface TSInfoMessage ()

@property (nonatomic, getter=wasRead) BOOL read;

@property (nonatomic, readonly) NSUInteger infoMessageSchemaVersion;

@end

#pragma mark -

@implementation TSInfoMessage

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (!self) {
        return self;
    }

    if (self.infoMessageSchemaVersion < 1) {
        _read = YES;
    }

    _infoMessageSchemaVersion = TSInfoMessageSchemaVersion;

    if (self.isDynamicInteraction) {
        self.read = YES;
    }

    return self;
}

- (instancetype)initWithTimestamp:(uint64_t)timestamp
                         inThread:(TSThread *)thread
                      messageType:(TSInfoMessageType)infoMessage
{
    // MJK TODO - remove senderTimestamp
    self = [super initMessageWithTimestamp:timestamp
                                  inThread:thread
                               messageBody:nil
                             attachmentIds:@[]
                          expiresInSeconds:0
                           expireStartedAt:0
                             quotedMessage:nil
                               linkPreview:nil
                   openGroupInvitationName:nil
                    openGroupInvitationURL:nil
                                serverHash:nil
                              paymentTxnid:nil
                             paymentAmount:nil
                              sharedContactMessage:nil];

    if (!self) {
        return self;
    }

    _messageType = infoMessage;
    _callState = TSInfoMessageCallStateUnknown;
    _infoMessageSchemaVersion = TSInfoMessageSchemaVersion;

    if (self.isDynamicInteraction) {
        self.read = YES;
    }

    return self;
}

- (instancetype)initWithTimestamp:(uint64_t)timestamp
                         inThread:(TSThread *)thread
                      messageType:(TSInfoMessageType)infoMessage
                    customMessage:(NSString *)customMessage
{
    self = [self initWithTimestamp:timestamp inThread:thread messageType:infoMessage];
    if (self) {
        _customMessage = customMessage;
    }
    return self;
}

- (instancetype)initWithTimestamp:(uint64_t)timestamp
                         inThread:(TSThread *)thread
                      messageType:(TSInfoMessageType)infoMessage
          unregisteredRecipientId:(NSString *)unregisteredRecipientId
{
    self = [self initWithTimestamp:timestamp inThread:thread messageType:infoMessage];
    if (self) {
        _unregisteredRecipientId = unregisteredRecipientId;
    }
    return self;
}

- (OWSInteractionType)interactionType
{
    return OWSInteractionType_Info;
}

- (NSString *)getCallMessagePreviewTextWithTransaction:(YapDatabaseReadTransaction *)transaction
{
    TSThread *thread = [self threadWithTransaction:transaction];
    if ([thread isKindOfClass: [TSContactThread class]]) {
        TSContactThread *contactThread = (TSContactThread *)thread;
        NSString *bchatID = contactThread.contactBChatID;
        NSString *name = [contactThread nameWithTransaction:transaction];
        if ([name isEqual:bchatID]) {
            name = [NSString stringWithFormat:@"%@...%@", [bchatID substringToIndex:4], [bchatID substringFromIndex:bchatID.length - 4]];
        }
        switch (_callState) {
            case TSInfoMessageCallStateIncoming:
                return [NSString stringWithFormat:NSLocalizedString(@"call_incoming", @""), name];
            case TSInfoMessageCallStateOutgoing:
                return [NSString stringWithFormat:NSLocalizedString(@"call_outgoing", @""), name];
            case TSInfoMessageCallStateMissed:
            case TSInfoMessageCallStatePermissionDenied:
                return [NSString stringWithFormat:NSLocalizedString(@"call_missed", @""), name];
            default:
                break;
        }
    }
    return _customMessage;
}

#pragma mark - Group update text in current language

+ (NSArray<NSBundle *> *)groupUpdateLanguageBundles
{
    static NSArray<NSBundle *> *bundles;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableArray<NSString *> *codes = [[NSBundle mainBundle].localizations mutableCopy];
        [codes removeObject:@"Base"];
        if ([codes containsObject:@"en"]) { [codes removeObject:@"en"]; [codes insertObject:@"en" atIndex:0]; }
        NSMutableArray<NSBundle *> *result = [NSMutableArray new];
        for (NSString *code in codes) {
            NSString *path = [[NSBundle mainBundle] pathForResource:code ofType:@"lproj"];
            NSBundle *bundle = path != nil ? [NSBundle bundleWithPath:path] : nil;
            if (bundle != nil) { [result addObject:bundle]; }
        }
        bundles = [result copy];
    });
    return bundles;
}

static NSString *OWSGroupUpdatePattern(NSString *format)
{
    NSString *escaped = [NSRegularExpression escapedPatternForString:format];
    return [escaped stringByReplacingOccurrencesOfString:@"%@" withString:@"(.*?)"];
}

static NSTextCheckingResult *_Nullable OWSGroupUpdateMatch(NSString *pattern, NSString *text)
{
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                           options:NSRegularExpressionDotMatchesLineSeparators
                                                                             error:nil];
    return [regex firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
}

- (nullable NSString *)relocalizedGroupUpdateText:(NSString *)stored
{
    if (stored.length == 0) { return nil; }

    static NSCache<NSString *, NSString *> *cache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ cache = [NSCache new]; });
    // GROUP_UPDATED changes with the selected language, so it works as the language part of the key
    NSString *cacheKey = [NSString stringWithFormat:@"%@|%@", NSLocalizedString(@"GROUP_UPDATED", @""), stored];
    NSString *cached = [cache objectForKey:cacheKey];
    if (cached != nil) { return cached.length > 0 ? cached : nil; }

    NSString *result = nil;
    for (NSBundle *bundle in [TSInfoMessage groupUpdateLanguageBundles]) {
        NSString *(^S)(NSString *) = ^NSString *(NSString *key) {
            NSString *value = [bundle localizedStringForKey:key value:nil table:nil];
            return (value.length > 0 && ![value isEqualToString:key]) ? value : nil;
        };
        NSString *updated = S(@"GROUP_UPDATED"), *youRemoved = S(@"YOU_WERE_REMOVED"), *left = S(@"GROUP_MEMBER_LEFT");
        NSString *title = S(@"GROUP_TITLE_CHANGED"), *removedMany = S(@"GROUP_MEMBERS_REMOVED");
        NSString *removedOne = S(@"GROUP_MEMBER_REMOVED"), *joined = S(@"GROUP_MEMBER_JOINED");
        if (!updated || !youRemoved || !left || !title || !removedMany || !removedOne || !joined) { continue; }

        if ([stored isEqualToString:updated]) { result = NSLocalizedString(@"GROUP_UPDATED", @""); break; }
        if ([stored isEqualToString:youRemoved]) { result = NSLocalizedString(@"YOU_WERE_REMOVED", @""); break; }

        NSTextCheckingResult *m = OWSGroupUpdateMatch([NSString stringWithFormat:@"^%@$", OWSGroupUpdatePattern(left)], stored);
        if (m != nil) {
            result = [NSString stringWithFormat:NSLocalizedString(@"GROUP_MEMBER_LEFT", @""), [stored substringWithRange:[m rangeAtIndex:1]]];
            break;
        }

        NSString *pattern = [NSString stringWithFormat:@"^(?:%@)?(?:%@|%@)?(?:%@)?(%@)?$",
                             OWSGroupUpdatePattern(title), OWSGroupUpdatePattern(removedMany),
                             OWSGroupUpdatePattern(removedOne), OWSGroupUpdatePattern(joined),
                             [NSRegularExpression escapedPatternForString:youRemoved]];
        m = OWSGroupUpdateMatch(pattern, stored);
        if (m == nil) { continue; }

        NSString *(^G)(NSUInteger) = ^NSString *(NSUInteger i) {
            NSRange r = [m rangeAtIndex:i];
            return r.location == NSNotFound ? nil : [stored substringWithRange:r];
        };
        NSString *newTitle = G(1), *removedA = G(2), *removedB = G(3), *joinedNames = G(4), *you = G(5);
        if (!newTitle && !removedA && !removedB && !joinedNames && !you) { continue; }

        NSMutableString *text = [NSMutableString new];
        if (newTitle) { [text appendFormat:NSLocalizedString(@"GROUP_TITLE_CHANGED", @""), newTitle]; }
        NSString *removedNames = removedA ?: removedB;
        if (removedNames) {
            BOOL plural = [removedMany isEqualToString:removedOne] ? [removedNames containsString:@", "] : (removedA != nil);
            [text appendFormat:NSLocalizedString(plural ? @"GROUP_MEMBERS_REMOVED" : @"GROUP_MEMBER_REMOVED", @""), removedNames];
        }
        if (joinedNames) { [text appendFormat:NSLocalizedString(@"GROUP_MEMBER_JOINED", @""), joinedNames]; }
        if (you) { [text appendString:NSLocalizedString(@"YOU_WERE_REMOVED", @"")]; }
        result = [text copy];
        break;
    }

    [cache setObject:(result ?: @"") forKey:cacheKey];
    return result;
}

- (NSString *)previewTextWithTransaction:(YapDatabaseReadTransaction *)transaction
{
    
    switch (_messageType) {
        case TSInfoMessageTypeGroupCreated:
            return NSLocalizedString(@"GROUP_CREATED", @"");
        case TSInfoMessageTypeGroupCurrentUserLeft:
            return NSLocalizedString(@"GROUP_YOU_LEFT", @"");
        case TSInfoMessageTypeGroupUpdated:
            return _customMessage != nil ? ([self relocalizedGroupUpdateText:_customMessage] ?: _customMessage) : NSLocalizedString(@"GROUP_UPDATED", @"");
        case TSInfoMessageTypeCall:
            return [self getCallMessagePreviewTextWithTransaction:transaction];
        case TSInfoMessageTypeMessageRequestAccepted:
            return NSLocalizedString(@"MESSAGE_REQUEST_ACCEPTED", @"");
        case TSInfoMessageTypeMessageRequestAcceptedByYou:
            return NSLocalizedString(@"MESSAGE_REQUESTS_ACCEPTED_BY_YOU", @"");
        case TSInfoMessageTypeGroupCurrentUserRemoved:
            return NSLocalizedString(@"YOU_WERE_REMOVED", @"");
        case TSInfoMessageTypeScreenshotNotification:
            return [NSString stringWithFormat:NSLocalizedString(@"screenshot_taken", @""), NSLocalizedString(@"YOU", @"")];
        default:
            break;
    }

    return @"Unknown Info Message Type";
}

#pragma mark - OWSReadTracking

- (BOOL)shouldAffectUnreadCounts
{
    switch (_messageType) {
        case TSInfoMessageTypeCall:
            return YES;
        default:
            return NO;
    }
}

- (uint64_t)expireStartedAt
{
    return 0;
}

- (void)markAsReadAtTimestamp:(uint64_t)readTimestamp
           trySendReadReceipt:(BOOL)trySendReadReceipt
                  transaction:(YapDatabaseReadWriteTransaction *)transaction
{
    if (_read) {
        return;
    }

    _read = YES;
    [self saveWithTransaction:transaction];

    // Ignore trySendReadReceipt, it doesn't apply to info messages.
}

@end

NS_ASSUME_NONNULL_END
