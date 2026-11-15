import AppKit
import CoreGraphics
import SkyLightWindow
import SwiftUI

/// Preview = safe floating panel. Lock = compact SkyLight card under the clock / above password.
@MainActor
final class LockScreenWindowManager {
    static let shared = LockScreenWindowManager()

    private var previewWindow: NSWindow?
    private var previewHosting: NSHostingView<AnyView>?
    private var lockWindow: NSWindow?
    private var lockHosting: NSHostingView<AnyView>?
    private var lockDelegated = false
    private var keyMonitor: Any?
    private var globalKillMonitor: Any?

    private init() {
        installKillSwitch()
    }

    func showPreview(rootView: some View) {
        hideLock()
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        // Full visible frame so dimmed backdrop + centered card; menu bar stays free.
        let frame = screen.visibleFrame
        let window = ensurePreviewWindow(frame: frame)
        apply(rootView, to: &previewHosting, window: window, size: frame.size)
        window.setFrame(frame, display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()
        window.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installLocalEscapeMonitor()
    }

    func showLock(rootView: some View) {
        hidePreview()
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        let frame = lockPanelFrame(on: screen)
        let window = ensureLockWindow(frame: frame)
        apply(rootView, to: &lockHosting, window: window, size: frame.size)
        window.setFrame(frame, display: true)

        if !lockDelegated {
            SkyLightOperator.shared.delegateWindow(window)
            lockDelegated = true
        }

        // Card only — never covers clock / password hit targets.
        window.ignoresMouseEvents = true
        window.alphaValue = 1
        window.orderFrontRegardless()
    }

    func updatePreview(rootView: some View) {
        previewHosting?.rootView = AnyView(rootView)
    }

    func updateLock(rootView: some View) {
        lockHosting?.rootView = AnyView(
            rootView
                .frame(width: LyricsOverlayView.panelSize.width, height: LyricsOverlayView.panelSize.height)
        )
        if let screen = NSScreen.main ?? NSScreen.screens.first, let lockWindow {
            let frame = lockPanelFrame(on: screen)
            lockWindow.setFrame(frame, display: true)
            lockHosting?.frame = CGRect(origin: .zero, size: frame.size)
        }
    }

    func hidePreview() {
        removeLocalEscapeMonitor()
        previewWindow?.orderOut(nil)
        previewWindow?.alphaValue = 0
    }

    func hideLock() {
        lockWindow?.orderOut(nil)
        lockWindow?.alphaValue = 0
    }

    func hideAll() {
        hidePreview()
        hideLock()
        NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
    }

    /// Under the clock, above the password field — centered, slightly below mid-screen.
    private func lockPanelFrame(on screen: NSScreen) -> NSRect {
        let size = LyricsOverlayView.panelSize
        let screenFrame = screen.frame
        let originX = screenFrame.midX - size.width / 2
        // Place panel just below vertical center so clock stays clear and auth UI below stays free.
        let originY = screenFrame.midY - size.height - 36
        let minY = screenFrame.minY + 160
        let maxY = screenFrame.maxY - size.height - 120
        return NSRect(
            x: originX,
            y: min(max(originY, minY), maxY),
            width: size.width,
            height: size.height
        )
    }

    private func apply(
        _ rootView: some View,
        to hosting: inout NSHostingView<AnyView>?,
        window: NSWindow,
        size: CGSize
    ) {
        let view = AnyView(rootView)
        if let hosting {
            hosting.rootView = view
            hosting.frame = CGRect(origin: .zero, size: size)
        } else {
            let host = NSHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: size)
            hosting = host
            window.contentView = host
        }
    }

    private func ensurePreviewWindow(frame: NSRect) -> NSWindow {
        if let previewWindow { return previewWindow }

        let window = EscapePanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.animationBehavior = .none
        previewWindow = window
        return window
    }

    private func ensureLockWindow(frame: NSRect) -> NSWindow {
        if let lockWindow { return lockWindow }

        let window = NSWindow(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.animationBehavior = .none
        if let content = window.contentView {
            content.wantsLayer = true
            content.layer?.masksToBounds = true
            content.layer?.cornerRadius = 28
        }
        lockWindow = window
        return window
    }

    private func installLocalEscapeMonitor() {
        removeLocalEscapeMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.hideAll()
                return nil
            }
            return event
        }
    }

    private func removeLocalEscapeMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func installKillSwitch() {
        globalKillMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let cmd = event.modifierFlags.contains(.command)
            let shift = event.modifierFlags.contains(.shift)
            if cmd, shift, event.keyCode == 37 {
                Task { @MainActor in self?.hideAll() }
            }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let cmd = event.modifierFlags.contains(.command)
            let shift = event.modifierFlags.contains(.shift)
            if cmd, shift, event.keyCode == 37 {
                self?.hideAll()
                return nil
            }
            return event
        }
    }
}

private final class EscapePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

extension Notification.Name {
    static let lingoForceHideOverlay = Notification.Name("lingo.forceHideOverlay")
}
