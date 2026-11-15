import AppKit
import CoreGraphics
import SkyLightWindow
import SwiftUI

/// Atoll-style lock-screen host: shielding level + SkyLight space.
@MainActor
final class LockScreenWindowManager {
    static let shared = LockScreenWindowManager()

    private var window: NSWindow?
    private var hosting: NSHostingView<AnyView>?
    private var hasDelegated = false
    private var previewing = false

    private init() {}

    var isVisible: Bool {
        window?.isVisible == true && (window?.alphaValue ?? 0) > 0.01
    }

    func show(rootView: some View, preview: Bool = false) {
        previewing = preview
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        let frame = screen.frame
        let window = ensureWindow(frame: frame)
        let view = AnyView(rootView)
        if let hosting {
            hosting.rootView = view
            hosting.frame = CGRect(origin: .zero, size: frame.size)
        } else {
            let host = NSHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: frame.size)
            hosting = host
            window.contentView = host
        }

        window.setFrame(frame, display: true)

        if !hasDelegated {
            SkyLightOperator.shared.delegateWindow(window)
            hasDelegated = true
        }

        window.alphaValue = 1
        window.orderFrontRegardless()
    }

    func hide() {
        previewing = false
        guard let window else { return }
        window.orderOut(nil)
        window.alphaValue = 0
    }

    func update(rootView: some View) {
        guard isVisible || previewing else { return }
        hosting?.rootView = AnyView(rootView)
    }

    private func ensureWindow(frame: NSRect) -> NSWindow {
        if let window { return window }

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
        window.ignoresMouseEvents = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.animationBehavior = .none
        self.window = window
        return window
    }
}
