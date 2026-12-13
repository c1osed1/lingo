import AppKit
import SwiftUI

@main
@MainActor
final class LingoApp: NSObject, NSApplicationDelegate {
    private var extra: StatusExtraController?
    private let extraModel = StatusExtraModel()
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
        setupStatusExtra()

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
