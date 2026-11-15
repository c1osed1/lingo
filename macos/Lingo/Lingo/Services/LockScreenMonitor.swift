import AppKit
import Foundation

@MainActor
final class LockScreenMonitor: ObservableObject {
    static let shared = LockScreenMonitor()

    @Published private(set) var isLocked = false

    private init() {
        let center = DistributedNotificationCenter.default()
        center.addObserver(
            self,
            selector: #selector(locked),
            name: .init("com.apple.screenIsLocked"),
            object: nil
        )
        center.addObserver(
            self,
            selector: #selector(unlocked),
            name: .init("com.apple.screenIsUnlocked"),
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(unlocked),
            name: NSWorkspace.sessionDidBecomeActiveNotification,
            object: nil
        )
    }

    @objc private func locked() {
        guard !isLocked else { return }
        isLocked = true
    }

    @objc private func unlocked() {
        guard isLocked else { return }
        isLocked = false
    }
}
