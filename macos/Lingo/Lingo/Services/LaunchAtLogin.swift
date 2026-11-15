import Foundation
import ServiceManagement

enum LaunchAtLogin {
    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> Bool {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                return true
            } catch {
                print("[LingoMac] LaunchAtLogin failed: \(error.localizedDescription)")
                return false
            }
        }
        return false
    }

    static func toggle() -> Bool {
        let next = !isEnabled
        _ = setEnabled(next)
        return isEnabled
    }
}
