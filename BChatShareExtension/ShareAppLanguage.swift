//
//  ShareAppLanguage.swift
//  BChatShareExtension
//
//  Created by admin on 28/12/26.
//  Copyright © 2026 Beldex International Limited OU. All rights reserved.


import UIKit
import ObjectiveC

// MARK: - In-app language for the Share Extension
//
// The main app saves the chosen language in the shared app group (AppLanguage.shareWithExtensions()).
// Every string looked up from this extension's bundle (including text built by
// SignalUtilitiesKit, e.g. the image preview screen) comes from that language,
// falling back to English, then to the key itself. Same approach as NSEAppLanguage in the
// Notification Service Extension.

enum ShareAppLanguage {
    static let appGroup = "group.com.beldex.bchat"
    static let preferredLanguageKey = "PreferredLanguage"

    private static var cachedCode: String?
    private static var cachedBundle: Bundle?

    /// Call once, as early as possible (first line of ShareViewController.loadView).
    static func install() {
        _ = swizzle
        applyLayoutDirection()
    }

    private static let swizzle: Void = {
        guard let original = class_getInstanceMethod(Bundle.self, #selector(Bundle.localizedString(forKey:value:table:))),
              let replacement = class_getInstanceMethod(Bundle.self, #selector(Bundle.share_localizedString(forKey:value:table:))) else { return }
        method_exchangeImplementations(original, replacement)
    }()

    /// Language code chosen in the app ("" if none was chosen).
    static var selectedCode: String {
        UserDefaults(suiteName: appGroup)?.string(forKey: preferredLanguageKey) ?? ""
    }

    static var isRTL: Bool {
        let code = selectedCode
        guard !code.isEmpty else { return false }
        return Locale.characterDirection(forLanguage: code) == .rightToLeft
    }

    /// Arabic: flip the layout of every view created after this call.
    private static func applyLayoutDirection() {
        let direction: UISemanticContentAttribute = isRTL ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = direction
        UINavigationBar.appearance().semanticContentAttribute = direction
    }

    static func lprojBundle(for code: String) -> Bundle? {
        guard let path = Bundle.main.path(forResource: code, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }

    /// Bundle for the language chosen in the app, or nil if none was chosen.
    static var selectedBundle: Bundle? {
        let code = selectedCode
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
    @objc fileprivate func share_localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        // After the swizzle, this name calls the original implementation.
        guard self === Bundle.main, let selected = ShareAppLanguage.selectedBundle else {
            return share_localizedString(forKey: key, value: value, table: tableName)
        }
        let selectedValue = selected.share_localizedString(forKey: key, value: value, table: tableName)
        if selectedValue != key { return selectedValue }
        if let english = ShareAppLanguage.englishBundle {
            let englishValue = english.share_localizedString(forKey: key, value: value, table: tableName)
            if englishValue != key { return englishValue }
        }
        if let value = value, !value.isEmpty { return value }
        return key
    }
}
