import AppKit
import SwiftUI

@main
@MainActor
final class LingoApp: NSObject, NSApplicationDelegate {
    /// `NSApplication.delegate` is weak — keep the instance for the whole process.
    private static var shared: LingoApp?
    private var extra: StatusExtraController?
    private let extraModel = StatusExtraModel()
    private let controller = LyricsController()

    static func main() {
        let app = NSApplication.shared
        let delegate = LingoApp()
        shared = delegate
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let boot = "didFinishLaunching args=\(ProcessInfo.processInfo.arguments)\n"
        try? boot.write(toFile: "/tmp/lingo-boot.log", atomically: true, encoding: .utf8)
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        SetupWindowController.shared.show()
        if !controller.previewVisible {
            controller.togglePreview()
        }
        try? "preview shown\n".write(toFile: "/tmp/lingo-boot.log", atomically: true, encoding: .utf8)
        setupStatusExtra()
        controller.start()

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
                self.reloadExtra()
            }
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(showPreviewFromNotification),
            name: .init("app.lingo.macos.showPreview"),
            object: nil
        )

        let dump = NSApp.windows.map { w in
            "title=\(w.title) vis=\(w.isVisible) alpha=\(w.alphaValue) frame=\(NSStringFromRect(w.frame)) level=\(w.level.rawValue)"
        }.joined(separator: "\n")
        let screens = NSScreen.screens.map { NSStringFromRect($0.frame) }.joined(separator: ",")
        let text = "windows=\(NSApp.windows.count) screens=\(screens)\n\(dump)\npreview=\(controller.previewVisible)\n"
        try? text.write(toFile: "/tmp/lingo-boot.log", atomically: true, encoding: .utf8)
    }

    @objc private func showPreviewFromNotification(_ notification: Notification) {
        if !controller.previewVisible {
            controller.togglePreview()
        }
        reloadExtra()
    }

    private func setupStatusExtra() {
        extraModel.refresh(from: controller)
        let extra = StatusExtraController(model: extraModel) { [weak self] action in
            self?.handle(action)
        }
        extra.onWillShow = { [weak self] in
            guard let self else { return }
            self.extraModel.refresh(from: self.controller)
            if !self.controller.isOverlayActive {
                DispatchQueue.main.async {
                    self.controller.spotify.pollOnce()
                }
            }
        }
        extra.install()
        self.extra = extra
    }

    private func reloadExtra() {
        extraModel.refresh(from: controller)
        extra?.reload()
    }

    private func handle(_ action: StatusExtraAction) {
        switch action {
        case .openSetup:
            SetupWindowController.shared.show()
        case .togglePreview:
            controller.togglePreview()
        case .forceHide:
            controller.hidePreview()
        case .toggleLock:
            controller.lockScreenEnabled.toggle()
            if !controller.lockScreenEnabled {
                LockScreenWindowManager.shared.hideLock()
            } else if controller.lockMonitor.isLocked {
                controller.syncActivity()
            }
            controller.syncActivity()
        case .modeEnRu:
            TranslationSettings.mode = .enRu
        case .modeChinese:
            TranslationSettings.mode = .chinese
        case .chineseToRu:
            TranslationSettings.chineseTarget = .russian
        case .chineseToEn:
            TranslationSettings.chineseTarget = .english
        case .frosted:
            PanelGlassStyle.current = .frosted
        case .liquid:
            PanelGlassStyle.current = .liquid
        case .autostart:
            _ = LaunchAtLogin.toggle()
        case .quit:
            LockScreenWindowManager.shared.hideAll()
            NSApp.terminate(nil)
            return
        }
        reloadExtra()
    }
}
