import Foundation

/// Matches Atoll `LockScreenGlassStyle`: Frosted (screenshot) vs Liquid (NSGlassEffectView).
enum PanelGlassStyle: String, CaseIterable, Identifiable {
    case frosted = "frosted"
    case liquid = "liquid"

    var id: String { rawValue }

    var menuTitle: String {
        switch self {
        case .frosted: return "Frosted Glass"
        case .liquid: return "Liquid Glass"
        }
    }

    var menuTitleRU: String {
        switch self {
        case .frosted: return "Матовое стекло"
        case .liquid: return "Liquid Glass"
        }
    }

    private static let defaultsKey = "lingo.panelGlassStyle"

    static var current: PanelGlassStyle {
        get {
            if let raw = UserDefaults.standard.string(forKey: defaultsKey),
               let style = PanelGlassStyle(rawValue: raw) {
                return style
            }
            // Default = frosted — same look as Atoll music panel screenshot.
            return .frosted
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: defaultsKey)
            NotificationCenter.default.post(name: .lingoGlassStyleChanged, object: newValue)
        }
    }
}

extension Notification.Name {
    static let lingoGlassStyleChanged = Notification.Name("lingo.glassStyleChanged")
}
