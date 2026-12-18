import Foundation

extension Notification.Name {
    static let snapPlainLanguageChanged = Notification.Name("SnapPlainLanguageChanged")
}

enum AppLanguage: String, CaseIterable {
    case system
    case zhHans = "zh-Hans"
    case en
}

/// 极简双语切换：每个调用点直接给中英文两套文案，不依赖 .lproj 资源包。
enum L10n {
    static var isEnglish: Bool {
        switch Preferences.shared.appLanguage {
        case .zhHans:
            return false
        case .en:
            return true
        case .system:
            let first = Locale.preferredLanguages.first ?? "zh"
            return !first.hasPrefix("zh")
        }
    }

    static func t(_ zh: String, _ en: String) -> String {
        isEnglish ? en : zh
    }
}