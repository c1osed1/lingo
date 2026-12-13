import AppKit
import ApplicationServices
import Foundation

enum Permissions {
    static var isSpotifyAutomationGranted: Bool {
        automationStatus(for: "com.spotify.client") == .granted
    }

    static var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    static var isReadyForPreview: Bool {
        // Allow preview UI even before grant — panel itself has the grant buttons.
        // Still prefer granted for "Открыть превью" CTA.
        isSpotifyAutomationGranted
    }

    enum AutomationStatus {
        case granted
        case denied
        case unknown
    }

    /// Snapshot only — never waits. Probing `AEDeterminePermissionToAutomateTarget` on the
    /// same queue as this read froze the UI (~1s after launch).
    static func automationStatus(for bundleID: String) -> AutomationStatus {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return cache[bundleID] ?? .unknown
    }

    static func refreshAutomationStatus(for bundleID: String = "com.spotify.client") {
        cacheLock.lock()
        if probing.contains(bundleID) {
            cacheLock.unlock()
            return
        }
        probing.insert(bundleID)
        cacheLock.unlock()

        probeQueue.async {
            let value = probeAutomationStatus(for: bundleID)
            cacheLock.lock()
            cache[bundleID] = value
            probing.remove(bundleID)
            cacheLock.unlock()
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .lingoAutomationStatusChanged, object: nil)
            }
        }
    }

    private static let probeQueue = DispatchQueue(label: "app.lingo.permissions.automation")
    private static let cacheLock = NSLock()
    private static var cache: [String: AutomationStatus] = [:]
    private static var probing: Set<String> = []

    private static func probeAutomationStatus(for bundleID: String) -> AutomationStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        let status = AEDeterminePermissionToAutomateTarget(
            target.aeDesc,
            typeWildCard,
            typeWildCard,
            false
        )
        switch status {
        case noErr:
            return .granted
        case OSStatus(errAEEventNotPermitted):
            return .denied
        default:
            return .unknown
        }
    }

    static func requestSpotifyAutomation() {
        let previous = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        if !isSpotifyRunning {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
                NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                promptSpotifyAutomation(restorePolicy: previous)
            }
        } else {
            promptSpotifyAutomation(restorePolicy: previous)
        }
    }

    static func requestAccessibility() {
        let previous = NSApp.activationPolicy()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        openAccessibilitySettings()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.setActivationPolicy(previous == .regular ? .regular : .accessory)
        }
    }

    static func openAutomationSettings() {
        openPrivacyPane("Privacy_Automation")
    }

    static func openAccessibilitySettings() {
        openPrivacyPane("Privacy_Accessibility")
    }

    private static func promptSpotifyAutomation(restorePolicy previous: NSApplication.ActivationPolicy) {
        let target = NSAppleEventDescriptor(bundleIdentifier: "com.spotify.client")
        let status = AEDeterminePermissionToAutomateTarget(
            target.aeDesc,
            typeWildCard,
            typeWildCard,
            true
        )
        print("[LingoMac] AEDeterminePermissionToAutomateTarget => \(status)")

        var error: NSDictionary?
        let script = """
        tell application "Spotify"
          try
            return player state as text
          on error errMsg
            return "err:" & errMsg
          end try
        end tell
        """
        _ = NSAppleScript(source: script)?.executeAndReturnError(&error)
        if let error {
            print("[LingoMac] AppleScript after prompt: \(error)")
            openAutomationSettings()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.setActivationPolicy(previous == .regular ? .regular : .accessory)
        }
    }

    private static var isSpotifyRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
    }

    private static func openPrivacyPane(_ anchor: String) {
        let candidates = [
            "x-apple.systempreferences:com.apple.preference.security?\(anchor)",
            "x-apple.systempreferences:com.apple.Settings.PrivacySecurity.extension?\(anchor)",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)",
        ]
        for urlString in candidates {
            if let url = URL(string: urlString), NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
