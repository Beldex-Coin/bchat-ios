//
//  Copyright (c) 2019 Open Whisper Systems. All rights reserved.
//

import Foundation

/**
 * Strings re-used in multiple places should be added here.
 */

// Computed (not stored) so the text follows a language change made inside the app without a restart.
@objc public class CommonStrings: NSObject {
    @objc
    static public var dismissButton: String { return NSLocalizedString("DISMISS_BUTTON_TEXT", comment: "Short text to dismiss current modal / actionsheet / screen") }
    @objc
    static public var cancelButton: String { return NSLocalizedString("CANCEL", comment: "Label for the cancel button in an alert or action sheet.") }
    @objc
    static public var doneButton: String { return NSLocalizedString("DONE", comment: "Label for generic done button.") }
    @objc
    static public var retryButton: String { return NSLocalizedString("RETRY_BUTTON_TEXT", comment: "Generic text for button that retries whatever the last action was.") }
    @objc
    static public var openSettingsButton: String { return NSLocalizedString("SETTINGS", comment: "Button text which opens the settings app") }
    @objc
    static public var errorAlertTitle: String { return NSLocalizedString("ALERT_ERROR_TITLE", comment: "") }
}

@objc public class MessageStrings: NSObject {
    @objc
    static public var newGroupDefaultTitle: String { return NSLocalizedString("NEW_GROUP_DEFAULT_TITLE", comment: "Used in place of the group name when a group has not yet been named.") }
    @objc
    static public var replyNotificationAction: String { return NSLocalizedString("REPLY", comment: "Notification action button title") }
    @objc
    static public var markAsReadNotificationAction: String { return NSLocalizedString("PUSH_MANAGER_MARKREAD", comment: "Notification action button title") }
    @objc
    static public var sendButton: String { return NSLocalizedString("SEND_BUTTON_TITLE", comment: "Label for the button to send a message") }
}

@objc
public class NotificationStrings: NSObject {
    @objc
    static public var incomingCallBody: String { return NSLocalizedString("CALL_INCOMING_NOTIFICATION_BODY", comment: "notification body") }
    @objc
    static public var missedCallBody: String { return NSLocalizedString("CALL_MISSED_NOTIFICATION_BODY", comment: "notification body") }
    @objc
    static public var missedCallBecauseOfIdentityChangeBody: String { return NSLocalizedString("CALL_MISSED_BECAUSE_OF_IDENTITY_CHANGE_NOTIFICATION_BODY", comment: "notification body") }
    @objc
    static public var incomingMessageBody: String { return NSLocalizedString("APN_Message", comment: "notification body") }
    @objc
    static public var incomingCollapsedMessagesBody: String { return NSLocalizedString("APN_Collapsed_Messages", comment: "collapsed notification body for background polling") }
    @objc
    static public var incomingGroupMessageTitleFormat: String { return NSLocalizedString("NEW_GROUP_MESSAGE_NOTIFICATION_TITLE", comment: "notification title. Embeds {{author name}} and {{group name}}") }
    @objc
    static public var failedToSendBody: String { return NSLocalizedString("SEND_FAILED_NOTIFICATION_BODY", comment: "notification body") }
}

@objc public class CallStrings: NSObject {
    @objc
    static public var callStatusFormat: String { return NSLocalizedString("CALL_STATUS_FORMAT", comment: "embeds {{Call Status}} in call screen label. For ongoing calls, {{Call Status}} is a seconds timer like 01:23, otherwise {{Call Status}} is a short text like 'Ringing', 'Busy', or 'Failed Call'") }
    @objc
    static public var confirmAndCallButtonTitle: String { return NSLocalizedString("SAFETY_NUMBER_CHANGED_CONFIRM_CALL_ACTION", comment: "alert button text to confirm placing an outgoing call after the recipients Safety Number has changed.") }
    @objc
    static public var callBackAlertTitle: String { return NSLocalizedString("CALL_USER_ALERT_TITLE", comment: "Title for alert offering to call a user.") }
    @objc
    static public var callBackAlertMessageFormat: String { return NSLocalizedString("CALL_USER_ALERT_MESSAGE_FORMAT", comment: "Message format for alert offering to call a user. Embeds {{the user's display name or phone number}}.") }
    @objc
    static public var callBackAlertCallButton: String { return NSLocalizedString("CALL_USER_ALERT_CALL_BUTTON", comment: "Label for call button for alert offering to call a user.") }
    // MARK: Notification actions
    @objc
    static public var callBackButtonTitle: String { return NSLocalizedString("CALLBACK_BUTTON_TITLE", comment: "notification action") }
    @objc
    static public var showThreadButtonTitle: String { return NSLocalizedString("SHOW_THREAD_BUTTON_TITLE", comment: "notification action") }
    @objc
    static public var answerCallButtonTitle: String { return NSLocalizedString("ANSWER_CALL_BUTTON_TITLE", comment: "notification action") }
    @objc
    static public var declineCallButtonTitle: String { return NSLocalizedString("REJECT_CALL_BUTTON_TITLE", comment: "notification action") }
}

@objc public class MediaStrings: NSObject {
    @objc
    static public var allMedia: String { return NSLocalizedString("ALL_MEDIA", comment: "nav bar button item") }
}

@objc public class SafetyNumberStrings: NSObject {
    @objc
    static public let confirmSendButton = NSLocalizedString("SAFETY_NUMBER_CHANGED_CONFIRM_SEND_ACTION",
                                                      comment: "button title to confirm sending to a recipient whose safety number recently changed")
}
