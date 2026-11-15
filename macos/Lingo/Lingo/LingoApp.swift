import AppKit
import SwiftUI

@main
@MainActor
final class LingoApp: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let controller = LyricsController()

    static func main() {
        let app = NSApplication.shared
        let delegate = LingoApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.start()
        setupMenu()

        NotificationCenter.default.addObserver(
            forName: .lingoStartPreviewFromSetup,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.controller.previewVisible {
                    self.controller.togglePreview()
                }
                self.refreshMenuTitles()
            }
        }

        // First launch: force setup before people hit preview blind.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if !Permissions.isReadyForPreview {
                SetupWindowController.shared.show()
            }
        }
    }

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // Menu bar needs a template glyph — full app icon looks like a harsh square here.
            button.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: "Lingo")
            button.image?.isTemplate = true
            button.toolTip = "Lingo"
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Lingo Mac", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())

        let setup = NSMenuItem(
            title: "Настроить права…",
            action: #selector(openSetup),
            keyEquivalent: ","
        )
        setup.target = self
        menu.addItem(setup)

        let preview = NSMenuItem(
            title: "Превью на экране",
            action: #selector(togglePreview),
            keyEquivalent: "p"
        )
        preview.target = self
        menu.addItem(preview)

        let hide = NSMenuItem(
            title: "Закрыть оверлей (⌘⇧L)",
            action: #selector(forceHide),
            keyEquivalent: "l"
        )
        hide.keyEquivalentModifierMask = [.command, .shift]
        hide.target = self
        menu.addItem(hide)

        let lockToggle = NSMenuItem(
            title: "На экране блокировки",
            action: #selector(toggleLockScreen),
            keyEquivalent: ""
        )
        lockToggle.target = self
        lockToggle.state = .off
        menu.addItem(lockToggle)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Lingo", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item

        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshMenuTitles() }
        }
    }

    private func refreshMenuTitles() {
        guard let menu = statusItem?.menu else { return }
        if let titleItem = menu.items.first {
            if let err = controller.spotify.lastError, !err.isEmpty {
                titleItem.title = "⚠️ " + String(err.prefix(40))
            } else {
                let label = controller.trackLabel
                titleItem.title = label.isEmpty ? "Lingo Mac" : String(label.prefix(42))
            }
        }
        if let preview = menu.items.first(where: { $0.action == #selector(togglePreview) }) {
            preview.title = controller.previewVisible ? "Скрыть превью" : "Превью на экране"
        }
        if let lock = menu.items.first(where: { $0.action == #selector(toggleLockScreen) }) {
            lock.state = controller.lockScreenEnabled ? .on : .off
        }
    }

    @objc private func openSetup() {
        SetupWindowController.shared.show()
    }

    @objc private func togglePreview() {
        // Always allow preview — if Automation missing, the card shows grant buttons.
        controller.togglePreview()
        refreshMenuTitles()
    }

    @objc private func forceHide() {
        controller.hidePreview()
        LockScreenWindowManager.shared.hideAll()
        refreshMenuTitles()
    }

    @objc private func toggleLockScreen() {
        controller.lockScreenEnabled.toggle()
        if !controller.lockScreenEnabled {
            LockScreenWindowManager.shared.hideLock()
        }
        refreshMenuTitles()
    }

    @objc private func quit() {
        LockScreenWindowManager.shared.hideAll()
        NSApp.terminate(nil)
    }
}
