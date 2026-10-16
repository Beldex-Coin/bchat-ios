// Copyright © 2025 Beldex International Limited OU. All rights reserved.

import Foundation
import BChatSnodeKit
import BChatMessagingKit

protocol SettingsViewModelDelegate: AnyObject {
    func voiceAndVideoCall(_ isEnabled: Bool)
}

@MainActor
final class SettingsViewModel {
    
    private(set) var settings: [SettingsSection: [SettingItem]] = [:]
    
    weak var delegate: SettingsViewModelDelegate?
    
    init() {
        loadData()
    }
    
    private func loadData() {
        settings = [
            .appAccess: [
                SettingItem(title: SettingInfo.screenSecurity.title, subtitle: SettingInfo.screenSecurity.subTitle, isOn: false, isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.screenSecurity.imageName),
                SettingItem(title: SettingInfo.incognitoKeyboard.title, subtitle: SettingInfo.incognitoKeyboard.subTitle, isOn: false, isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.incognitoKeyboard.imageName)
            ],
            .communication: [
                SettingItem(title: SettingInfo.readReceipts.title, subtitle: SettingInfo.readReceipts.subTitle, isOn: OWSReadReceiptManager.shared().areReadReceiptsEnabled(), isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.readReceipts.imageName),
                SettingItem(title: SettingInfo.typeIndicators.title, subtitle: SettingInfo.typeIndicators.subTitle, isOn: SSKEnvironment.shared.typingIndicators.areTypingIndicatorsEnabled(), isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.typeIndicators.imageName),
                SettingItem(title: SettingInfo.sendLinkPreviews.title, subtitle: SettingInfo.sendLinkPreviews.subTitle, isOn: SSKPreferences.areLinkPreviewsEnabled, isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.sendLinkPreviews.imageName),
                SettingItem(title: SettingInfo.voiceAndVideoCalls.title, subtitle: SettingInfo.voiceAndVideoCalls.subTitle, isOn: SSKPreferences.areCallsEnabled, isEnabled: true, isToggleSwitch: true, iconName: SettingInfo.voiceAndVideoCalls.imageName),
                SettingItem(title: SettingInfo.onionRouting.title, subtitle: SettingInfo.onionRouting.subTitle, isOn: false, isEnabled: true, isToggleSwitch: false, iconName: SettingInfo.onionRouting.imageName, detailText: SSKPreferences.onionRoutingHops.displayName),
                SettingItem(title: SettingInfo.clearConversationHistory.title, subtitle: SettingInfo.clearConversationHistory.subTitle, isOn: false, isEnabled: true, isToggleSwitch: false, iconName: SettingInfo.clearConversationHistory.imageName)
            ]
        ]
    }
    
    /// Persists the user's hops choice, applies it to the routing layer and refreshes the row so it
    /// shows the new value.
    func selectOnionRoutingHops(_ hops: OnionRoutingHops, completionHandler: @escaping () -> Void) {
        SSKPreferences.onionRoutingHops = hops
        OnionRequestAPI.onionRoutingEnabled = (hops != .noHops)
        switch hops {
        case .noHops:
            OnionRequestAPI.disableOnionRouting()
        case .oneHop, .threeHops:
            OnionRequestAPI.setOnionRequestPathCount(hops.rawValue)
        }
        guard var items = settings[.communication],
              let index = items.firstIndex(where: { $0.title == SettingInfo.onionRouting.title }) else {
            completionHandler()
            return
        }
        items[index].detailText = hops.displayName
        settings[.communication] = items
        completionHandler()
    }
    
    func toggleSwitch(for indexPath: IndexPath, completionHandler: @escaping () -> Void) {
        let section = SettingsSection.allCases[indexPath.section]
        guard var items = settings[section] else { return }
        items[indexPath.row].isOn.toggle()
        settings[section] = items
        completionHandler()
    }
    
    func switchValueChanged(rowAt indexPath: IndexPath) {
        let section = SettingsSection.allCases[indexPath.section]
        guard let items = settings[section] else { return }
        let isEnabled = items[indexPath.row].isOn
        if items[indexPath.row].title == SettingInfo.screenSecurity.title {
        } else if items[indexPath.row].title == SettingInfo.incognitoKeyboard.title {
        } else if items[indexPath.row].title == SettingInfo.readReceipts.title {
            OWSReadReceiptManager.shared().setAreReadReceiptsEnabled(isEnabled)
        } else if items[indexPath.row].title == SettingInfo.typeIndicators.title {
            SSKEnvironment.shared.typingIndicators.setTypingIndicatorsEnabled(value: isEnabled)
        } else if items[indexPath.row].title == SettingInfo.sendLinkPreviews.title {
            SSKPreferences.areLinkPreviewsEnabled = isEnabled
        } else if items[indexPath.row].title == SettingInfo.voiceAndVideoCalls.title {
            delegate?.voiceAndVideoCall(isEnabled)
        }
    }
}
