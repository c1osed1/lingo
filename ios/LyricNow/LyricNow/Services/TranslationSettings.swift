import Foundation
import Combine

/// EN↔RU (default) or into Chinese; when lyrics are Chinese, pick RU or EN.
enum TranslationMode: String, CaseIterable, Identifiable {
    case enRu
    case chinese

    var id: String { rawValue }

    var title: String {
        switch self {
        case .enRu: return "EN ↔ RU"
        case .chinese: return "→ 中文"
        }
    }
}

enum ChineseTarget: String, CaseIterable, Identifiable {
    case russian
    case english

    var id: String { rawValue }

    var title: String {
        switch self {
        case .russian: return "中文 → Русский"
        case .english: return "中文 → English"
        }
    }
}

enum TranslationDefaults {
    static let modeKey = "lingo.translationMode"
    static let chineseTargetKey = "lingo.chineseTarget"

    static var mode: TranslationMode {
        if let raw = UserDefaults.standard.string(forKey: modeKey),
           let mode = TranslationMode(rawValue: raw) {
            return mode
        }
        return .enRu
    }

    static var chineseTarget: ChineseTarget {
        if let raw = UserDefaults.standard.string(forKey: chineseTargetKey),
           let target = ChineseTarget(rawValue: raw) {
            return target
        }
        return .russian
    }
}

@MainActor
final class TranslationSettings: ObservableObject {
    static let shared = TranslationSettings()

    @Published var mode: TranslationMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: TranslationDefaults.modeKey) }
    }

    @Published var chineseTarget: ChineseTarget {
        didSet { UserDefaults.standard.set(chineseTarget.rawValue, forKey: TranslationDefaults.chineseTargetKey) }
    }

    private init() {
        mode = TranslationDefaults.mode
        chineseTarget = TranslationDefaults.chineseTarget
    }
}
