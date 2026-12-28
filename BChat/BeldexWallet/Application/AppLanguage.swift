//
//  AppLanguage.swift
//

import Foundation
import UIKit
import ObjectiveC.runtime

private struct LocalizationPath {
    static func path(for identifier: String) -> String? {
        Bundle.main.path(forResource: identifier, ofType: "lproj")
    }
}

@objcMembers
final class AppLocalization: NSObject {
    private static var didBootstrap = false

    static func bootstrap() {
        guard !didBootstrap else { return }
        didBootstrap = true
        Bundle.swizzleAppLocalization()
        UILabel.swizzleNaturalTextAlignment()
        UITextField.swizzleNaturalTextAlignment()
        AppLanguage.manager.applyLayoutDirection()
        // Copy the chosen language to the shared app group so the notification extension uses it too
        // (also covers users who picked a language before this was added).
        AppLanguage.manager.shareWithExtensions()
    }
    
    /// True when the language chosen inside the app is right -to left (e.g . Arabic)
    static var isRTL: Bool {
        return AppLanguage.manager.current.isRTL
    }

    /// Locale of the language chosen inside the app (used by date formatters)
    static var currentLocale: Locale {
        return Locale(identifier: AppLanguage.manager.current.bundleIdentifier)
    }
}

public func LocalizedString(key: String, comment: String) -> String {
    return NSLocalizedString(key, comment: comment)
}

final class AppLanguage: NSObject {

    enum Lang: String, CaseIterable {
        case english = "en"
        case spanish = "es"
        case german = "de"
        case japanese = "ja"
        case arabic = "ar"
        case portuguese = "pt"
        case russian = "ru"
        case turkish = "tr"
        case chinese = "zh-Hans"
        case korean = "ko"
        case vietnamese = "vi-VN"

        var displayName: String {
            switch self {
            case .english:
                return "English"
            case .spanish:
                return "Español"
            case .german:
                return "Deutsch"
            case .japanese:
                return "日本語"
            case .arabic:
                return "العربية"
            case .portuguese:
                return "Português"
            case .russian:
                return "Русский"
            case .turkish:
                return "Türkçe"
            case .chinese:
                return "中文"
            case .korean:
                return "한국어"
            case .vietnamese:
                return "Tiếng Việt"
            }
        }
        
        // Kept English on purpose.
        var englishName: String {
            switch self {
            case .english: return "English"
            case .spanish: return "Spanish"
            case .german: return "German"
            case .japanese: return "Japanese"
            case .arabic: return "Arabic"
            case .portuguese: return "Portuguese"
            case .russian: return "Russian"
            case .turkish: return "Turkish"
            case .chinese: return "Chinese"
            case .korean: return "Korean"
            case .vietnamese: return "Vietnamese"
            }
        }

        var bundleIdentifier: String {
            rawValue
        }
        
        var isRTL: Bool {
            return Locale.characterDirection(forLanguage: bundleIdentifier) == .rightToLeft
        }

        static func language(for identifier: String) -> Lang? {
            let normalized = identifier.lowercased()

            return allCases.first { language in
                let bundleIdentifier = language.bundleIdentifier.lowercased()
                return normalized == bundleIdentifier || normalized.hasPrefix(bundleIdentifier + "-") || normalized.hasPrefix(bundleIdentifier + "_")
            }
        }
    }

    static let manager: AppLanguage = { AppLanguage() }()
    static let PreferredLanguageKey: String = "PreferredLanguage"
    /// App group shared with the notification extension (same as SignalApplicationGroup).
    static let sharedAppGroup: String = "group.com.beldex.bchat"

    /// Saves the in-app language where the notification extension can read it,
    /// so push notification text is in the same language as the app.
    func shareWithExtensions() {
        UserDefaults(suiteName: AppLanguage.sharedAppGroup)?.set(current.bundleIdentifier, forKey: AppLanguage.PreferredLanguageKey)
    }

    // MARK: - Properties (Public)

    public var current: Lang {
        get {
            guard
                let storedValue = UserDefaults.standard.string(forKey: AppLanguage.PreferredLanguageKey),
                storedValue.isEmpty == false,
                let language = Lang.language(for: storedValue)
            else {
                return .english
            }
            return language
        }
        set {
            guard newValue != current else { return }
            lang.value = newValue
            UserDefaults.standard.set(newValue.bundleIdentifier, forKey: AppLanguage.PreferredLanguageKey)
            shareWithExtensions()
            applyLayoutDirection()
            NotificationCenter.default.post(name: .appLanguageDidChange, object: nil)
        }
    }

    var supportedLanguages: [Lang] {
        Lang.allCases
    }

    lazy var lang = {
        Observable<Lang>(current)
    }()

    func bundle(for language: Lang) -> Bundle? {
        guard let path = LocalizationPath.path(for: language.bundleIdentifier) else {
            return nil
        }
        return Bundle(path: path)
    }
    
    // Flips the layout of every view created after this call. The root view controller is rebuilt right after change (reloadRootViewController), so all screens pick this up.
    func applyLayoutDirection() {
        let attribute: UISemanticContentAttribute = current.isRTL ? .forceRightToLeft : .forceLeftToRight
        UIView.appearance().semanticContentAttribute = attribute
        UINavigationBar.appearance().semanticContentAttribute = attribute
        UITabBar.appearance().semanticContentAttribute = attribute
        UISearchBar.appearance().semanticContentAttribute = attribute
        UITextField.appearance().semanticContentAttribute = attribute
        UITextView.appearance().semanticContentAttribute = attribute
        // Table/collection views pass their own direction to their cells, so set them explicitly too.
        UITableView.appearance().semanticContentAttribute = attribute
        UITableViewCell.appearance().semanticContentAttribute = attribute
        UICollectionView.appearance().semanticContentAttribute = attribute
        UICollectionViewCell.appearance().semanticContentAttribute = attribute
        UIStackView.appearance().semanticContentAttribute = attribute
    }
}

extension Bundle {
    static func swizzleAppLocalization() {
        _ = appLocalizationSwizzle
    }

    private static let appLocalizationSwizzle: Void = {
        let originalSelector = #selector(Bundle.localizedString(forKey:value:table:))
        let swizzledSelector = #selector(Bundle.bchat_localizedString(forKey:value:table:))

        guard
            let originalMethod = class_getInstanceMethod(Bundle.self, originalSelector),
            let swizzledMethod = class_getInstanceMethod(Bundle.self, swizzledSelector)
        else {
            return
        }

        method_exchangeImplementations(originalMethod, swizzledMethod)
    }()

    @objc func bchat_localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        guard self === Bundle.main else {
            return bchat_localizedString(forKey: key, value: value, table: tableName)
        }

        let languageManager = AppLanguage.manager
        let selectedLanguage = languageManager.current

        if let selectedBundle = languageManager.bundle(for: selectedLanguage) {
            let selectedValue = selectedBundle.bchat_localizedString(forKey: key, value: value, table: tableName)
            if selectedValue != key {
                return selectedValue
            }
        }

        if selectedLanguage != .english,
           let englishBundle = languageManager.bundle(for: .english) {
            let englishValue = englishBundle.bchat_localizedString(forKey: key, value: value, table: tableName)
            if englishValue != key {
                return englishValue
            }
        }
        // Never return an empty string for a missing key: show the given default, or the key itself.
        if let value = value, !value.isEmpty { return value }
        return key
    }
}

// MARK: - Natural text alignment for the in-app language
//
// `.natural` text alignment follows the *device* language, not the language chosen inside the app.
// So with the device in English and the app in Arabic, every `.natural` label stays left-aligned
// (and the reverse when the device is Arabic and the app is English).
// These hooks turn `.natural` into `.left` / `.right` for the in-app language when a label or
// text field is shown. Labels set to `.center`, `.left` or `.right` on purpose are not touched.

private func bchatSwizzle(_ cls: AnyClass, _ original: Selector, _ swizzled: Selector) {
    guard let originalMethod = class_getInstanceMethod(cls, original),
          let swizzledMethod = class_getInstanceMethod(cls, swizzled) else { return }
    // Add first, so we never exchange the inherited UIView implementation for every view.
    if class_addMethod(cls, original, method_getImplementation(swizzledMethod), method_getTypeEncoding(swizzledMethod)) {
        class_replaceMethod(cls, swizzled, method_getImplementation(originalMethod), method_getTypeEncoding(originalMethod))
    } else {
        method_exchangeImplementations(originalMethod, swizzledMethod)
    }
}

private var bchatResolvedNaturalAlignment: NSTextAlignment {
    return AppLocalization.isRTL ? .right : .left
}

extension UILabel {
    static func swizzleNaturalTextAlignment() { _ = labelAlignmentSwizzle }

    private static let labelAlignmentSwizzle: Void = {
        bchatSwizzle(UILabel.self, #selector(UILabel.didMoveToWindow), #selector(UILabel.bchat_label_didMoveToWindow))
    }()

    @objc func bchat_label_didMoveToWindow() {
        bchat_label_didMoveToWindow()
        if window != nil, textAlignment == .natural {
            textAlignment = bchatResolvedNaturalAlignment
        }
    }
}

extension UITextField {
    static func swizzleNaturalTextAlignment() { _ = textFieldAlignmentSwizzle }

    private static let textFieldAlignmentSwizzle: Void = {
        bchatSwizzle(UITextField.self, #selector(UITextField.didMoveToWindow), #selector(UITextField.bchat_textField_didMoveToWindow))
    }()

    @objc func bchat_textField_didMoveToWindow() {
        bchat_textField_didMoveToWindow()
        if window != nil, textAlignment == .natural {
            textAlignment = bchatResolvedNaturalAlignment
        }
    }
}

extension UIRectCorner {
    /// Swaps left and right corners when the in-app language is right-to-left (message bubbles are mirrored).
    var mirroredForInAppLanguage: UIRectCorner {
        guard AppLocalization.isRTL, self != .allCorners else { return self }
        var result: UIRectCorner = []
        if contains(.topLeft) { result.insert(.topRight) }
        if contains(.topRight) { result.insert(.topLeft) }
        if contains(.bottomLeft) { result.insert(.bottomRight) }
        if contains(.bottomRight) { result.insert(.bottomLeft) }
        return result
    }
}

extension UIEdgeInsets {
    // Swap left and right in right to left languages for buttons Image/button spacing.
    var mirrorForInAppLanguage: UIEdgeInsets {
        guard AppLocalization.isRTL else { return self }
        return UIEdgeInsets(
            top: top,
            left: right,
            bottom: bottom,
            right: left
        )
    }
}

extension UIImage {
    /// Flips the image horizontally when the in-app language is right-to-left.
    /// (`imageFlippedForRightToLeftLayoutDirection()` follows the device language, not the in-app one.)
    func bchatFlippedIfRTL() -> UIImage {
        return AppLocalization.isRTL ? withHorizontallyFlippedOrientation() : self
    }
}
