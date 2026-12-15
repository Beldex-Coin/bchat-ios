import UserNotifications
import BackgroundTasks
import BChatMessagingKit
import SignalUtilitiesKit
import CallKit
import PromiseKit
import os
import ObjectiveC.runtime

public final class NotificationServiceExtension : UNNotificationServiceExtension {
    private var didPerformSetup = false
    private var areVersionMigrationsComplete = false
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var request: UNNotificationRequest?
    
    public static let isFromRemoteKey = "remote"
    public static let threadIdKey = "Signal.AppNotificationsUserInfoKey.threadId"
    public static let threadNotificationCounter = "BChat.AppNotificationsUserInfoKey.threadNotificationCounter"
    
    // MARK: Did receive a remote push notification request
    
    override public func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        NSLog("[Push Debug][NSE] didReceive invoked. userInfo keys: %@",
              request.content.userInfo.keys.map { "\($0)" }.joined(separator: ", "))
        let log = Logger(subsystem: "com.beldex.bchat.ShareExtension", category: "push")
        log.info("Received payload: \(request.content.userInfo)")
        self.contentHandler = contentHandler
        self.request = request
        // Use the language chosen inside the app (not the device language) for notification text
        NSEAppLanguage.install()
        guard let notificationContent = request.content.mutableCopy() as? UNMutableNotificationContent else { return self.completeSilenty() }
        
        // Abort if the main app is running
        var isMainAppAndActive = false
        var isCallOngoing = false
        if let sharedUserDefaults = UserDefaults(suiteName: "group.com.beldex.bchat") {
            isMainAppAndActive = sharedUserDefaults.bool(forKey: "isMainAppActive")
            isCallOngoing = sharedUserDefaults.bool(forKey: "isCallOngoing")
        }
        guard !isMainAppAndActive else { return self.completeSilenty() }
        
        // Perform main setup
        DispatchQueue.main.sync { self.setUpIfNecessary() { } }
        
        // Handle the push notification
        AppReadiness.runNowOrWhenAppDidBecomeReady {
            let openGorupPollingPromises = self.pollForOpenGroups()
            defer {
                when(resolved: openGorupPollingPromises).done { _ in
                    self.completeSilenty()
                }
            }
            guard let base64EncodedData = notificationContent.userInfo["ENCRYPTED_DATA"] as! String?, let data = Data(base64Encoded: base64EncodedData),
                  let envelope = try? MessageWrapper.unwrap(data: data), let envelopeAsData = try? envelope.serializedData() else {
                return self.handleFailure(for: notificationContent)
            }
            // HACK: It is important to use writeSync() here to avoid a race condition
            // where the completeSilenty() is called before the local notification request
            // is added to notification center.
            Storage.writeSync { transaction in // Intentionally capture self
                do {
                    let (message, proto) = try MessageReceiver.parse(envelopeAsData, openGroupMessageServerID: nil, using: transaction)
                    if let visibleMessage = message as? VisibleMessage {
                        let decryptedText = visibleMessage.text
                        ?? "<no text: attachment, reaction, payment, or other message type>"
                    }
                    switch message {
                    case let visibleMessage as VisibleMessage:
                        let tsMessageID = try MessageReceiver.handleVisibleMessage(visibleMessage, associatedWithProto: proto, openGroupID: nil, isBackgroundPoll: false, using: transaction)
                        
                        // Remove the notificaitons if there is an outgoing messages from a linked device
                        if let tsMessage = TSMessage.fetch(uniqueId: tsMessageID, transaction: transaction), tsMessage.isKind(of: TSOutgoingMessage.self), let threadID = tsMessage.thread(with: transaction).uniqueId {
                            let semaphore = DispatchSemaphore(value: 0)
                            let center = UNUserNotificationCenter.current()
                            center.getDeliveredNotifications { notifications in
                                let matchingNotifications = notifications.filter({ $0.request.content.userInfo[NotificationServiceExtension.threadIdKey] as? String == threadID})
                                center.removeDeliveredNotifications(withIdentifiers: matchingNotifications.map({ $0.request.identifier }))
                                // Hack: removeDeliveredNotifications seems to be async,need to wait for some time before the delivered notifications can be removed.
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { semaphore.signal() }
                            }
                            semaphore.wait()
                        }
                        
                    case let unsendRequest as UnsendRequest:
                        MessageReceiver.handleUnsendRequest(unsendRequest, using: transaction)
                    case let closedGroupControlMessage as ClosedGroupControlMessage:  // New code added.
                        MessageReceiver.handleClosedGroupControlMessage(closedGroupControlMessage, using: transaction)
                        if case let .new(_, name, _, _, _, _) = closedGroupControlMessage.kind {
                            notificationContent.title = "BChat"
                            notificationContent.body = "You have been added to the secret group \"\(name)\""
                            self.handleSuccess(for: notificationContent)
                        } else {
                            self.completeSilenty()   // other group updates: no alert
                        }
                    case let callMessage as CallMessage:
                        MessageReceiver.handleCallMessage(callMessage, using: transaction)
                        guard case .preOffer = callMessage.kind else { return self.completeSilenty() }
                        if !SSKPreferences.areCallsEnabled {
                            if let sender = callMessage.sender, let thread = TSContactThread.fetch(for: sender, using: transaction), !thread.isMessageRequest(using: transaction) {
                                self.insertCallInfoMessage(for: callMessage, in: thread, reason: .permissionDenied, using: transaction)
                            }
                            break
                        }
                        if isCallOngoing {
                            if let sender = callMessage.sender, let thread = TSContactThread.fetch(for: sender, using: transaction), !thread.isMessageRequest(using: transaction) {
                                // Handle call in busy state
                                let message = CallMessage()
                                message.uuid = callMessage.uuid
                                message.kind = .endCall
                                SNLog("[Calls] Sending end call message because there is an ongoing call.")
                                MessageSender.sendNonDurably(message, in: thread, using: transaction).retainUntilComplete()
                                self.insertCallInfoMessage(for: callMessage, in: thread, reason: .missed, using: transaction)
                            }
                            break
                        }
                        self.handleSuccessForIncomingCall(for: callMessage, using: transaction)
                    default: break
                    }
                } catch {
                    if let error = error as? MessageReceiver.Error, error.isRetryable {
                        switch error {
                        case .invalidGroupPublicKey, .noGroupKeyPair: self.completeSilenty()
                        default: self.handleFailure(for: notificationContent)
                        }
                    }
                }
            }
        }
    }
    
    private func insertCallInfoMessage(for message: CallMessage, in thread: TSThread, reason: TSInfoMessageCallState, using transaction: YapDatabaseReadWriteTransaction) {
        guard let sender = message.sender, let uuid = message.uuid else { return }
        var receivedCalls = Storage.shared.getReceivedCalls(for: sender, using: transaction)
        if !receivedCalls.contains(uuid) {
            let infoMessage = TSInfoMessage.from(message, associatedWith: thread)
            infoMessage.updateCallInfoMessage(reason, using: transaction)
            SSKEnvironment.shared.notificationsManager?.notifyUser(forIncomingCall: infoMessage, in: thread, transaction: transaction)
            receivedCalls.insert(uuid)
            Storage.shared.setReceivedCalls(to: receivedCalls, for: sender, using: transaction)
        }
    }
    
    // MARK: Setup
    
    private func setUpIfNecessary(completion: @escaping () -> Void) {
        AssertIsOnMainThread()
        
        // The NSE will often re-use the same process, so if we're
        // already set up we want to do nothing; we're already ready
        // to process new messages.
        guard !didPerformSetup else { return }
        
        didPerformSetup = true
        
        // This should be the first thing we do.
        SetCurrentAppContext(NotificationServiceExtensionContext())
        
        _ = AppVersion.sharedInstance()
        
        Cryptography.seedRandom()
        
        // We should never receive a non-voip notification on an app that doesn't support
        // app extensions since we have to inform the service we wanted these, so in theory
        // this path should never occur. However, the service does have our push token
        // so it is possible that could change in the future. If it does, do nothing
        // and don't disturb the user. Messages will be processed when they open the app.
        guard OWSPreferences.isReadyForAppExtensions() else { return completeSilenty() }
        
        AppSetup.setupEnvironment(
            appSpecificSingletonBlock: {
                SSKEnvironment.shared.notificationsManager = NSENotificationPresenter()
            },
            migrationCompletion: { [weak self] _, needsConfigSync in
                self?.versionMigrationsDidComplete(needsConfigSync: needsConfigSync)
                completion()
            }
        )
        
        NotificationCenter.default.addObserver(self, selector: #selector(storageIsReady), name: .StorageIsReady, object: nil)
    }
    
    @objc
    private func versionMigrationsDidComplete(needsConfigSync: Bool) {
        AssertIsOnMainThread()
        
        areVersionMigrationsComplete = true
        
        // If we need a config sync then trigger it now
        if needsConfigSync {
            MessageSender.syncConfiguration(forceSyncNow: true).retainUntilComplete()
        }
        
        checkIsAppReady()
    }
    
    @objc
    private func storageIsReady() {
        AssertIsOnMainThread()
        
        checkIsAppReady()
    }
    
    @objc
    private func checkIsAppReady() {
        AssertIsOnMainThread()
        
        // Only mark the app as ready once.
        guard !AppReadiness.isAppReady() else { return }
        
        // App isn't ready until storage is ready AND all version migrations are complete.
        guard OWSStorage.isStorageReady() && areVersionMigrationsComplete else { return }
        
        SignalUtilitiesKit.Configuration.performMainSetup()
        
        // Note that this does much more than set a flag; it will also run all deferred blocks.
        AppReadiness.setAppIsReady()
    }
    
    // MARK: Handle completion
    override public func serviceExtensionTimeWillExpire() {
        // Time's up: deliver our best attempt (the generic alert) instead of dropping it.
        guard let contentHandler = contentHandler, let request = request,
              let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return }
        self.contentHandler = nil
        handleFailure(for: content)
    }
    
    private func completeSilenty() {
        SNLog("Complete silenty")
        guard let contentHandler = contentHandler else { return }
        self.contentHandler = nil
        contentHandler(.init())   // empty content = suppress; the real alert was already posted locally
    }
    
    private func handleSuccessForIncomingCall(for callMessage: CallMessage, using transaction: YapDatabaseReadWriteTransaction) {
        if #available(iOSApplicationExtension 14.5, *), SSKPreferences.isCallKitSupported {
            if let uuid = callMessage.uuid, let caller = callMessage.sender, let timestamp = callMessage.sentTimestamp {
                let payload: JSON = ["uuid": uuid, "caller": caller, "timestamp": timestamp]
                CXProvider.reportNewIncomingVoIPPushPayload(payload) { error in
                    if let error = error {
                        self.handleFailureForVoIP(for: callMessage, using: transaction)
                        SNLog("Failed to notify main app of call message: \(error)")
                    } else {
                        self.completeSilenty()
                        SNLog("Successfully notified main app of call message.")
                    }
                }
            }
        } else {
            self.handleFailureForVoIP(for: callMessage, using: transaction)
        }
    }
    
    private func handleFailureForVoIP(for callMessage: CallMessage, using transaction: YapDatabaseReadWriteTransaction) {
        let notificationContent = UNMutableNotificationContent()
        notificationContent.userInfo = [ NotificationServiceExtension.isFromRemoteKey : true ]
        notificationContent.title = "BChat"
        
        // Badge Number
        let newBadgeNumber = CurrentAppContext().appUserDefaults().integer(forKey: "currentBadgeNumber") + 1
        notificationContent.badge = NSNumber(value: newBadgeNumber)
        CurrentAppContext().appUserDefaults().set(newBadgeNumber, forKey: "currentBadgeNumber")
        
        if let sender = callMessage.sender, let contact = Storage.shared.getContact(with: sender, using: transaction) {
            let senderDisplayName = contact.displayName(for: .regular) ?? sender
            notificationContent.body = String(format: NSLocalizedString("CALL_NOTIFICATION_FORMAT", comment: ""), senderDisplayName)
        } else {
            notificationContent.body = NSLocalizedString("PUSH_INCOMING_CALL", comment: "")
        }
        let identifier = self.request?.identifier ?? UUID().uuidString
        let request = UNNotificationRequest(identifier: identifier, content: notificationContent, trigger: nil)
        let semaphore = DispatchSemaphore(value: 0)
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                SNLog("Failed to add notification request due to error:\(error)")
            }
            semaphore.signal()
        }
        semaphore.wait()
        SNLog("Add remote notification request")
    }
    
    private func handleSuccess(for content: UNMutableNotificationContent) {
        contentHandler!(content)
    }
    
    private func handleFailure(for content: UNMutableNotificationContent) {
        content.body = NSLocalizedString("PUSH_NEW_MESSAGE", comment: "")
        content.title = "BChat"
        content.userInfo = [ NotificationServiceExtension.isFromRemoteKey : true ]
        guard let contentHandler = contentHandler else { return }
        self.contentHandler = nil
        contentHandler(content)
    }
    
    // MARK: Poll for open groups
    
    private func pollForOpenGroups() -> [Promise<Void>] {
        var promises: [Promise<Void>] = []
        let servers = Set(Storage.shared.getAllV2OpenGroups().values.map { $0.server })
        servers.forEach { server in
            let poller = OpenGroupPollerV2(for: server)
            let promise = poller.poll(isBackgroundPoll: true).timeout(seconds: 20, timeoutError: NotificationServiceError.timeout)
            promises.append(promise)
        }
        return promises
    }
    
    private enum NotificationServiceError: Error {
        case timeout
    }
}

// MARK: - In-app language for notification text
//
// The main app saves the chosen language in the shared app group (AppLanguage.shareWithExtensions()).
// Here, every string looked up from this extension's bundle (including text built by
// BChatMessagingKit / SignalUtilitiesKit, e.g. "Voice message") comes from that language,
// falling back to English, then to the key itself.

private enum NSEAppLanguage {
    static let appGroup = "group.com.beldex.bchat"
    static let preferredLanguageKey = "PreferredLanguage"

    private static var cachedCode: String?
    private static var cachedBundle: Bundle?

    static func install() { _ = swizzle }

    private static let swizzle: Void = {
        guard let original = class_getInstanceMethod(Bundle.self, #selector(Bundle.localizedString(forKey:value:table:))),
              let replacement = class_getInstanceMethod(Bundle.self, #selector(Bundle.nse_localizedString(forKey:value:table:))) else { return }
        method_exchangeImplementations(original, replacement)
    }()

    static func lprojBundle(for code: String) -> Bundle? {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }

    /// Bundle for the language chosen in the app, or nil if none was chosen.
    static var selectedBundle: Bundle? {
        let code = UserDefaults(suiteName: appGroup)?.string(forKey: preferredLanguageKey) ?? ""
        guard !code.isEmpty else { return nil }
        if code != cachedCode {
            cachedCode = code
            cachedBundle = lprojBundle(for: code)
        }
        return cachedBundle
    }

    static let englishBundle: Bundle? = lprojBundle(for: "en")
}

extension Bundle {
    @objc fileprivate func nse_localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        // After the swizzle, this name calls the original implementation.
        guard self === Bundle.main, let selected = NSEAppLanguage.selectedBundle else {
            return nse_localizedString(forKey: key, value: value, table: tableName)
        }
        let selectedValue = selected.nse_localizedString(forKey: key, value: value, table: tableName)
        if selectedValue != key { return selectedValue }
        if let english = NSEAppLanguage.englishBundle {
            let englishValue = english.nse_localizedString(forKey: key, value: value, table: tableName)
            if englishValue != key { return englishValue }
        }
        if let value = value, !value.isEmpty { return value }
        return key
    }
}
