import AppKit
import Foundation
import IOKit.pwr_mgt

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

/// Keeps the panel lit on the lock screen while Spotify is playing (not paused).
enum DisplayWakeAssert {
    private static var assertionID: IOPMAssertionID = 0
    private static var held = false

    static func setEnabled(_ enabled: Bool) {
        if enabled {
            guard !held else { return }
            var id: IOPMAssertionID = 0
            let status = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Lingo lock-screen lyrics" as CFString,
                &id
            )
            if status == kIOReturnSuccess {
                assertionID = id
                held = true
                print("[LingoMac] display wake assert ON")
            } else {
                print("[LingoMac] display wake assert failed status=\(status)")
            }
        } else {
            guard held else { return }
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            held = false
            print("[LingoMac] display wake assert OFF")
        }
    }
}
