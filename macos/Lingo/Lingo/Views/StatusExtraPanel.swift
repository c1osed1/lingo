import AppKit
import SwiftUI

/// Window-style menu extra (Cursor/Amnesia), not `NSMenu`.
/// On macOS 27 MenuBarAgent often highlights `NSStatusItem.menu` without presenting it.
@MainActor
final class StatusExtraController: NSObject {
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var hosting: NSHostingView<StatusExtraView>?
    private var outsideMonitor: Any?
    private var localMonitor: Any?
    private let model: StatusExtraModel
    private let onAction: (StatusExtraAction) -> Void
    var onWillShow: (() -> Void)?

    init(model: StatusExtraModel, onAction: @escaping (StatusExtraAction) -> Void) {
        self.model = model
        self.onAction = onAction
        super.init()
    }

    func install() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        // No autosaveName — Control Center can restore VisibleCC=false and hide the extra.
        item.isVisible = true
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "text.alignleft", accessibilityDescription: "Lingo")
            button.image?.isTemplate = true
            button.toolTip = "Lingo"
            button.target = self
            button.action = #selector(toggleFromButton(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        statusItem = item
        rebuildPanel()
    }

    func reload() {
        hosting?.rootView = StatusExtraView(model: model, action: handle)
        if panel?.isVisible == true {
            layoutPanel()
        }
    }

    func hide() {
        panel?.orderOut(nil)
        statusItem?.button?.highlight(false)
        removeMonitors()
    }

    @objc private func toggleFromButton(_ sender: Any?) {
        if panel?.isVisible == true {
            hide()
        } else {
            show()
        }
    }

    private func show() {
        onWillShow?()
        hosting?.rootView = StatusExtraView(model: model, action: handle)
        layoutPanel()
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        statusItem?.button?.highlight(true)
        installMonitors()
    }

    private func handle(_ action: StatusExtraAction) {
        hide()
        onAction(action)
    }

    private func rebuildPanel() {
        let view = StatusExtraView(model: model, action: handle)
        let host = NSHostingView(rootView: view)
        host.translatesAutoresizingMaskIntoConstraints = false

        let panel = ExtraPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 420),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.animationBehavior = .utilityWindow
        panel.contentView = host

        self.panel = panel
        self.hosting = host
    }

    private func layoutPanel() {
        guard let panel, let host = hosting, let button = statusItem?.button else { return }
        host.invalidateIntrinsicContentSize()
        let fitting = host.fittingSize
        let width = max(268, min(320, fitting.width))
        let height = max(120, fitting.height)
        host.frame = NSRect(x: 0, y: 0, width: width, height: height)
        panel.setContentSize(NSSize(width: width, height: height))

        guard let buttonWindow = button.window else { return }
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        var x = buttonFrame.maxX - width
        var y = buttonFrame.minY - height - 5
        if let screen = buttonWindow.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            x = min(max(visible.minX + 8, x), visible.maxX - width - 8)
            if y < visible.minY + 8 {
                y = buttonFrame.maxY + 5
            }
        }
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func installMonitors() {
        removeMonitors()
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown, event.keyCode == 53 {
                self.hide()
                return nil
            }
            if event.type == .leftMouseDown || event.type == .rightMouseDown {
                if let panel = self.panel, let win = event.window, win != panel {
                    if win == self.statusItem?.button?.window {
                        return event
                    }
                    self.hide()
                }
            }
            return event
        }
    }

    private func removeMonitors() {
        if let outsideMonitor {
            NSEvent.removeMonitor(outsideMonitor)
            self.outsideMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
    }
}

@MainActor
final class StatusExtraModel: ObservableObject {
    @Published var title = "Lingo Mac"
    @Published var previewTitle = "Превью на экране"
    @Published var lockOn = true
    @Published var mode: TranslationMode = .enRu
    @Published var chineseTarget: ChineseTarget = .russian
    @Published var glass: PanelGlassStyle = .frosted
    @Published var autostart = false

    func refresh(from controller: LyricsController) {
        if let err = controller.spotify.lastError, !err.isEmpty {
            title = "⚠️ " + String(err.prefix(40))
        } else {
            let label = controller.trackLabel
            title = label.isEmpty ? "Lingo Mac" : String(label.prefix(42))
        }
        previewTitle = controller.previewVisible ? "Скрыть превью" : "Превью на экране"
        lockOn = controller.lockScreenEnabled
        mode = TranslationSettings.mode
        chineseTarget = TranslationSettings.chineseTarget
        glass = PanelGlassStyle.current
        autostart = LaunchAtLogin.isEnabled
    }
}

enum StatusExtraAction {
    case openSetup
    case togglePreview
    case forceHide
    case toggleLock
    case modeEnRu
    case modeChinese
    case chineseToRu
    case chineseToEn
    case frosted
    case liquid
    case autostart
    case quit
}

private final class ExtraPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private struct StatusExtraView: View {
    @ObservedObject var model: StatusExtraModel
    let action: (StatusExtraAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 6)

            row(model.previewTitle, action: .togglePreview)
            row("Скрыть превью (⌘⇧L)", action: .forceHide)
            check("На экране блокировки", on: model.lockOn, action: .toggleLock)
            row("Настроить права…", action: .openSetup)

            section("Перевод")
            check(TranslationMode.enRu.menuTitleRU, on: model.mode == .enRu, action: .modeEnRu)
            check(TranslationMode.chinese.menuTitleRU, on: model.mode == .chinese, action: .modeChinese)
            check(ChineseTarget.russian.menuTitleRU, on: model.chineseTarget == .russian, action: .chineseToRu)
            check(ChineseTarget.english.menuTitleRU, on: model.chineseTarget == .english, action: .chineseToEn)

            section("Материал панели")
            check(PanelGlassStyle.frosted.menuTitleRU, on: model.glass == .frosted, action: .frosted)
            check(PanelGlassStyle.liquid.menuTitleRU, on: model.glass == .liquid, action: .liquid)

            Divider().padding(.vertical, 4)
            check("Автозапуск", on: model.autostart, action: .autostart)
            row("Quit Lingo", action: .quit)
        }
        .padding(.bottom, 8)
        .frame(width: 276)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func section(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Divider().padding(.vertical, 4)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.bottom, 2)
        }
    }

    private func row(_ title: String, action: StatusExtraAction) -> some View {
        Button {
            self.action(action)
        } label: {
            Text(title)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func check(_ title: String, on: Bool, action: StatusExtraAction) -> some View {
        Button {
            self.action(action)
        } label: {
            HStack {
                Text(title)
                    .font(.system(size: 13))
                Spacer()
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
