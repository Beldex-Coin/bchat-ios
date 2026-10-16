//
//  Copyright (c) 2019 Open Whisper Systems. All rights reserved.
//

import Foundation
import BChatSnodeKit

/// Number of intermediate snodes a message is routed through.
///
/// Raw values are persisted on disk, so they must never be reordered or reused.
public enum OnionRoutingHops: Int {
    /// Send messages directly, without any intermediary node.
    case noHops = 0

    /// Route messages through one intermediary node.
    case oneHop = 1

    /// Route messages through three intermediary nodes.
    case threeHops = 3

    /// Every option in the order they are presented to the user.
    public static let allCases: [OnionRoutingHops] = [.noHops, .oneHop, .threeHops]

    /// Localized name of the option, e.g. "3 Hops".
    public var displayName: String {
        switch self {
        case .noHops:
            return NSLocalizedString("ONION_ROUTING_NO_HOPS", comment: "Onion routing option: send messages directly without intermediary nodes")
        case .oneHop:
            return NSLocalizedString("ONION_ROUTING_ONE_HOP", comment: "Onion routing option: route messages through one intermediary node")
        case .threeHops:
            return NSLocalizedString("ONION_ROUTING_THREE_HOPS", comment: "Onion routing option: route messages through three intermediary nodes")
        }
    }

    /// Localized explanation of the option, shown underneath the option list.
    public var optionDescription: String {
        switch self {
        case .noHops:
            return NSLocalizedString("ONION_ROUTING_NO_HOPS_DESCRIPTION", comment: "Description of the onion routing option that sends messages directly")
        case .oneHop:
            return NSLocalizedString("ONION_ROUTING_ONE_HOP_DESCRIPTION", comment: "Description of the onion routing option that uses one intermediary node")
        case .threeHops:
            return NSLocalizedString("ONION_ROUTING_THREE_HOPS_DESCRIPTION", comment: "Description of the onion routing option that uses three intermediary nodes")
        }
    }

    /// The selected value shown on the settings row. Options that carry a "(Default)" qualifier
    /// place it on a second line, matching Android's `OnionRoutingPreference`.
    public var settingsDisplayValue: String {
        let name = displayName
        guard let range = name.range(of: " (") else { return name }
        let head = String(name[..<range.lowerBound])
        let qualifier = String(name[range.lowerBound...]).trimmingCharacters(in: .whitespaces)
        return head + "\n" + qualifier
    }
}

@objc
public class SSKPreferences: NSObject {
    // Never instantiate this class.
    private override init() {}

    private static let collection = "SSKPreferences"

    // MARK: -

    private static let areLinkPreviewsEnabledKey = "areLinkPreviewsEnabled"

    @objc
    public static var areLinkPreviewsEnabled: Bool {
        get {
            return getBool(key: areLinkPreviewsEnabledKey, defaultValue: true)
        }
        set {
            setBool(newValue, key: areLinkPreviewsEnabledKey)
        }
    }
    
    // MARK: -
    private static let areCallsEnabledKey = "areCallsEnabled"

    @objc
    public static var areCallsEnabled: Bool {
        get {
            return getBool(key: areCallsEnabledKey, defaultValue: false)
        }
        set {
            setBool(newValue, key: areCallsEnabledKey)
        }
    }
    
    @objc
    public static var isCallKitSupported: Bool {
        let userLocale = NSLocale.current
        
        guard let regionCode = userLocale.regionCode else { return false }
        
        if regionCode.contains("CN") ||
            regionCode.contains("CHN") {
            return false
        } else {
            return true
        }
    }
    
    // MARK: -
    /// Onion routing hop count selected by the user.
    ///
    /// This is backed by `OnionRequestAPI` because the routing layer lives in BChatSnodeKit, which
    /// cannot import BChatMessagingKit. The persisted keys are owned by `OnionRequestAPI`.
    public static var onionRoutingHops: OnionRoutingHops {
        get { return OnionRoutingHops(rawValue: OnionRequestAPI.onionRoutingPathCount) ?? .threeHops }
        set { OnionRequestAPI.onionRoutingPathCount = newValue.rawValue }
    }

    //Gif first time permission enabled
    private static let areGifPermissionEnabledKey = "areGifPermissionEnabled"

    @objc
    public static var isGifPermissionEnabled: Bool {
        get {
            return getBool(key: areGifPermissionEnabledKey, defaultValue: false)
        }
        set {
            setBool(newValue, key: areGifPermissionEnabledKey)
        }
    }

    // MARK: -

    private static let hasSavedThreadKey = "hasSavedThread"

    @objc
    public static var hasSavedThread: Bool {
        get {
            return getBool(key: hasSavedThreadKey)
        }
        set {
            setBool(newValue, key: hasSavedThreadKey)
        }
    }
    
    // Keep Chat Archive:-
    private static let keepChatArchiveKey = "keepChatArchive"

    @objc
    public static var keepChatArchive: Bool {
        get {
            return getBool(key: keepChatArchiveKey, defaultValue: false)
        }
        set {
            setBool(newValue, key: keepChatArchiveKey)
        }
    }
    
    @objc
    public class func setHasSavedThread(value: Bool, transaction: YapDatabaseReadWriteTransaction) {
        transaction.setBool(value,
                            forKey: hasSavedThreadKey,
                            inCollection: collection)
    }

    // MARK: -

    private class func getBool(key: String, defaultValue: Bool = false) -> Bool {
        return OWSPrimaryStorage.dbReadConnection().bool(forKey: key, inCollection: collection, defaultValue: defaultValue)
    }

    private class func setBool(_ value: Bool, key: String) {
        OWSPrimaryStorage.dbReadWriteConnection().setBool(value, forKey: key, inCollection: collection)
    }
}
