import AppKit
import SwiftUI

@main
@MainActor
final class LingoApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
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

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(showPreviewFromNotification),
            name: .init("app.lingo.macos.showPreview"),
            object: nil
        )

        // First launch: force setup before people hit preview blind.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if !Permissions.isReadyForPreview {
                SetupWindowController.shared.show()
            }
        }

        if ProcessInfo.processInfo.arguments.contains("--preview")
            || ProcessInfo.processInfo.environment["LINGO_PREVIEW"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.controller.togglePreview()
            }
        }
    }

    @objc private func showPreviewFromNotification(_ notification: Notification) {
        if !controller.previewVisible {
            controller.togglePreview()
        }
        refreshMenuTitles()
    }

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // Menu bar needs a template glyph — full app icon looks like a harsh square here.
            button.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: "Lingo")
            button.image?.isTemplate = true
            button.toolTip = "Lingo"
            // Manual popUp: on recent macOS, `item.menu` alone can highlight without opening (accessory apps).
            button.target = self
            button.action = #selector(showStatusMenu(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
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
            title: "Скрыть превью (⌘⇧L)",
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
        lockToggle.state = .on
        menu.addItem(lockToggle)

        menu.addItem(.separator())

        let glassHeader = NSMenuItem(title: "Материал панели", action: nil, keyEquivalent: "")
        menu.addItem(glassHeader)

        let frosted = NSMenuItem(
            title: PanelGlassStyle.frosted.menuTitleRU,
            action: #selector(selectFrostedGlass),
            keyEquivalent: ""
        )
        frosted.target = self
        menu.addItem(frosted)

        let liquid = NSMenuItem(
            title: PanelGlassStyle.liquid.menuTitleRU,
            action: #selector(selectLiquidGlass),
            keyEquivalent: ""
        )
        liquid.target = self
        menu.addItem(liquid)

        menu.addItem(.separator())

        let autostart = NSMenuItem(
            title: "Автозапуск",
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        autostart.target = self
        menu.addItem(autostart)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Lingo", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        menu.delegate = self
        statusMenu = menu
        statusItem = item
        refreshMenuTitles()
    }

    @objc private func showStatusMenu(_ sender: NSStatusBarButton) {
        guard let menu = statusMenu else { return }
        if !controller.isOverlayActive {
            controller.spotify.pollOnce()
        }
        refreshMenuTitles()
        let anchor = NSPoint(x: sender.bounds.midX, y: sender.bounds.minY - 2)
        menu.popUp(positioning: nil, at: anchor, in: sender)
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshMenuTitles()
    }

    private func refreshMenuTitles() {
        guard let menu = statusMenu else { return }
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
        let style = PanelGlassStyle.current
        if let frosted = menu.items.first(where: { $0.action == #selector(selectFrostedGlass) }) {
            frosted.state = style == .frosted ? .on : .off
        }
        if let liquid = menu.items.first(where: { $0.action == #selector(selectLiquidGlass) }) {
            liquid.state = style == .liquid ? .on : .off
        }
        if let autostart = menu.items.first(where: { $0.action == #selector(toggleLaunchAtLogin) }) {
            autostart.state = LaunchAtLogin.isEnabled ? .on : .off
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
        // Close only preview — lock card stays while the screen is locked.
        controller.hidePreview()
        refreshMenuTitles()
    }

    @objc private func toggleLockScreen() {
        controller.lockScreenEnabled.toggle()
        if !controller.lockScreenEnabled {
            LockScreenWindowManager.shared.hideLock()
        } else if controller.lockMonitor.isLocked {
            // Re-show if already locked when re-enabled.
            controller.syncActivity()
        }
        controller.syncActivity()
        refreshMenuTitles()
    }

    @objc private func selectFrostedGlass() {
        PanelGlassStyle.current = .frosted
        refreshMenuTitles()
    }

    @objc private func selectLiquidGlass() {
        PanelGlassStyle.current = .liquid
        refreshMenuTitles()
    }

    @objc private func toggleLaunchAtLogin() {
        _ = LaunchAtLogin.toggle()
        refreshMenuTitles()
    }

    @objc private func quit() {
        LockScreenWindowManager.shared.hideAll()
        NSApp.terminate(nil)
    }
}
