import Foundation

/// EN↔RU (default) or into Chinese; when lyrics are Chinese, pick RU or EN.
enum TranslationMode: String, CaseIterable, Identifiable {
    case enRu
    case chinese

    var id: String { rawValue }

    var menuTitleRU: String {
        switch self {
        case .enRu: return "EN ↔ RU"
        case .chinese: return "→ 中文"
        }
    }

    var menuTitleEN: String {
        switch self {
        case .enRu: return "EN ↔ RU"
        case .chinese: return "→ Chinese"
        }
    }
}

enum ChineseTarget: String, CaseIterable, Identifiable {
    case russian
    case english

    var id: String { rawValue }

    var menuTitleRU: String {
        switch self {
        case .russian: return "中文 → Русский"
        case .english: return "中文 → English"
        }
    }

    var menuTitleEN: String {
        switch self {
        case .russian: return "Chinese → Russian"
        case .english: return "Chinese → English"
        }
    }
}

enum TranslationSettings {
    private static let modeKey = "lingo.translationMode"
    private static let chineseTargetKey = "lingo.chineseTarget"

    static var mode: TranslationMode {
        get {
            if let raw = UserDefaults.standard.string(forKey: modeKey),
               let mode = TranslationMode(rawValue: raw) {
                return mode
            }
            return .enRu
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: modeKey)
            NotificationCenter.default.post(name: .lingoTranslationSettingsChanged, object: nil)
        }
    }

    static var chineseTarget: ChineseTarget {
        get {
            if let raw = UserDefaults.standard.string(forKey: chineseTargetKey),
               let target = ChineseTarget(rawValue: raw) {
                return target
            }
            return .russian
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: chineseTargetKey)
            NotificationCenter.default.post(name: .lingoTranslationSettingsChanged, object: nil)
        }
    }
}

extension Notification.Name {
    static let lingoTranslationSettingsChanged = Notification.Name("lingo.translationSettingsChanged")
}
