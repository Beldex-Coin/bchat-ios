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
        AppLanguage.manager.applyLayoutDirection()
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

extension UIImage {
    /// Flips the image horizontally when the in-app language is right-to-left.
    /// (`imageFlippedForRightToLeftLayoutDirection()` follows the device language, not the in-app one.)
    func bchatFlippedIfRTL() -> UIImage {
        return AppLocalization.isRTL ? withHorizontallyFlippedOrientation() : self
    }
}
