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
    }

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: "Lingo")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Lingo Mac", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())

        let preview = NSMenuItem(
            title: "Превью на экране",
            action: #selector(togglePreview),
            keyEquivalent: "p"
        )
        preview.target = self
        menu.addItem(preview)

        let lockToggle = NSMenuItem(
            title: "На экране блокировки",
            action: #selector(toggleLockScreen),
            keyEquivalent: ""
        )
        lockToggle.target = self
        lockToggle.state = .on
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
            let label = controller.trackLabel
            titleItem.title = label.isEmpty ? "Lingo Mac" : String(label.prefix(42))
        }
        if let preview = menu.items.first(where: { $0.action == #selector(togglePreview) }) {
            preview.title = controller.previewVisible ? "Скрыть превью" : "Превью на экране"
        }
        if let lock = menu.items.first(where: { $0.action == #selector(toggleLockScreen) }) {
            lock.state = controller.lockScreenEnabled ? .on : .off
        }
    }

    @objc private func togglePreview() {
        controller.togglePreview()
        refreshMenuTitles()
    }

    @objc private func toggleLockScreen() {
        controller.lockScreenEnabled.toggle()
        if !controller.lockScreenEnabled, !controller.previewVisible {
            LockScreenWindowManager.shared.hide()
        }
        refreshMenuTitles()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
