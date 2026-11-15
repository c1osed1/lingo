import AppKit
import CoreGraphics
import ObjectiveC
import QuartzCore
import SkyLightWindow
import SwiftUI

/// Preview + lock overlays. Window stays full-bleed; the rounded card morphs in SwiftUI
/// (resizing an NSWindow looks like a hard square).
@MainActor
final class LockScreenWindowManager {
    static let shared = LockScreenWindowManager()

    private var previewWindow: NSWindow?
    private var previewHosting: NSHostingView<AnyView>?
    private var previewGlass: NSView?
    private var lockWindow: NSWindow?
    private var lockHosting: NSHostingView<AnyView>?
    private var lockGlass: NSView?
    private var lockDelegated = false
    private var keyMonitor: Any?
    private var globalKillMonitor: Any?
    private var overlayExpanded = false

    private let cardCorner: CGFloat = 36

    var previewIsVisible: Bool {
        guard let previewWindow else { return false }
        return previewWindow.isVisible && previewWindow.alphaValue > 0.01
    }

    var lockIsVisible: Bool {
        guard let lockWindow else { return false }
        return lockWindow.isVisible && lockWindow.alphaValue > 0.01
    }

    private init() {
        installKillSwitch()
        NotificationCenter.default.addObserver(
            forName: .lingoGlassStyleChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildGlassLayers() }
        }
    }

    func rebuildGlassLayers() {
        rebuildGlass(for: &previewGlass, hosting: previewHosting, window: previewWindow)
        rebuildGlass(for: &lockGlass, hosting: lockHosting, window: lockWindow)
    }

    private func rebuildGlass(
        for glass: inout NSView?,
        hosting: NSHostingView<AnyView>?,
        window: NSWindow?
    ) {
        guard let window, let container = window.contentView else { return }
        let size = container.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let lockBand = window === lockWindow
        let wasHidden = glass?.isHidden ?? overlayExpanded
        glass?.removeFromSuperview()
        let g = makeGlassView(cornerRadius: cardCorner, frame: centeredCardFrame(in: size, lockBand: lockBand))
        g.isHidden = wasHidden
        g.alphaValue = wasHidden ? 0 : 1
        container.addSubview(g, positioned: .below, relativeTo: hosting)
        glass = g
        updateHitTesting(in: container, size: size, lockBand: lockBand)
    }

    func showPreview(rootView: some View) {
        hideLock()
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        let frame = screen.visibleFrame
        let window = ensurePreviewWindow(frame: frame)
        apply(rootView, to: &previewHosting, glass: &previewGlass, window: window, size: frame.size)
        window.setFrame(frame, display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()
        window.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installLocalEscapeMonitor()
        setOverlayExpanded(overlayExpanded)
    }

    func showLock(rootView: some View) {
        hidePreview()
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        // Full-bleed always — card is a rounded view inside (not a square window resize).
        let frame = screen.frame
        let window = ensureLockWindow(frame: frame)
        apply(rootView, to: &lockHosting, glass: &lockGlass, window: window, size: frame.size)
        window.setFrame(frame, display: true)

        if !lockDelegated {
            SkyLightOperator.shared.delegateWindow(window)
            lockDelegated = true
        }

        window.ignoresMouseEvents = false
        window.alphaValue = 1
        window.orderFrontRegardless()
        setOverlayExpanded(false)
    }

    func updatePreview(rootView: some View) { _ = rootView }
    func updateLock(rootView: some View) { _ = rootView }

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

    /// Compact rounded card ↔ fullscreen. Morphs glass/hit area; window size stays put.
    func setOverlayExpanded(_ expanded: Bool) {
        overlayExpanded = expanded

        let glasses: [NSView?] = [previewGlass, lockGlass]
        for glass in glasses {
            guard let glass else { continue }
            if expanded {
                // Instant hide — concurrent glass spring + SwiftUI morph was fighting for GPU.
                glass.alphaValue = 0
                glass.isHidden = true
            } else {
                glass.isHidden = false
                glass.alphaValue = 1
            }
        }

        if let container = lockWindow?.contentView {
            updateHitTesting(in: container, size: container.bounds.size, lockBand: true)
            syncGlassFrame(lockGlass, in: container.bounds.size, lockBand: true)
        }
        if let container = previewWindow?.contentView {
            updateHitTesting(in: container, size: container.bounds.size, lockBand: false)
            syncGlassFrame(previewGlass, in: container.bounds.size, lockBand: false)
        }
    }

    private func syncGlassFrame(_ glass: NSView?, in size: CGSize, lockBand: Bool) {
        guard let glass, !overlayExpanded else { return }
        glass.frame = centeredCardFrame(in: size, lockBand: lockBand)
        applyRoundedMask(to: glass, radius: cardCorner)
    }

    private func updateHitTesting(in container: NSView, size: CGSize, lockBand: Bool) {
        guard let overlay = container as? OverlayContainerView else { return }
        overlay.cardOnlyHits = !overlayExpanded
        overlay.cardRect = centeredCardFrame(in: size, lockBand: lockBand)
    }

    /// Must match SwiftUI `LyricsOverlayView.lockCardOffsetY` — never gate on `isVisible`
    /// (apply runs before orderFront, which used to park glass at true center while content dropped).
    private func centeredCardFrame(in size: CGSize, lockBand: Bool) -> CGRect {
        let card = LyricsOverlayView.panelSize
        let y: CGFloat
        if lockBand {
            let originY = size.height / 2 - card.height - LyricsOverlayView.lockDownshift
            y = min(max(originY, 170), size.height - card.height - 140)
        } else {
            y = (size.height - card.height) / 2
        }
        return CGRect(
            x: (size.width - card.width) / 2,
            y: y,
            width: card.width,
            height: card.height
        )
    }

    private func apply(
        _ rootView: some View,
        to hosting: inout NSHostingView<AnyView>?,
        glass: inout NSView?,
        window: NSWindow,
        size: CGSize
    ) {
        let container: OverlayContainerView
        if let existing = window.contentView as? OverlayContainerView {
            container = existing
        } else {
            let built = OverlayContainerView(frame: CGRect(origin: .zero, size: size))
            built.wantsLayer = true
            window.contentView = built
            container = built
        }
        let lockBand = window === lockWindow
        container.frame = CGRect(origin: .zero, size: size)
        container.cardOnlyHits = !overlayExpanded
        container.cardRect = centeredCardFrame(in: size, lockBand: lockBand)

        if glass == nil {
            let g = makeGlassView(cornerRadius: cardCorner, frame: centeredCardFrame(in: size, lockBand: lockBand))
            container.addSubview(g, positioned: .below, relativeTo: nil)
            glass = g
        } else if let g = glass {
            if glassNeedsRebuild(g) {
                g.removeFromSuperview()
                let rebuilt = makeGlassView(cornerRadius: cardCorner, frame: centeredCardFrame(in: size, lockBand: lockBand))
                container.addSubview(rebuilt, positioned: .below, relativeTo: hosting)
                glass = rebuilt
            } else {
                g.frame = centeredCardFrame(in: size, lockBand: lockBand)
                applyRoundedMask(to: g, radius: cardCorner)
            }
        }

        let view = AnyView(rootView)
        if let hosting {
            hosting.rootView = view
            hosting.frame = CGRect(origin: .zero, size: size)
            if hosting.superview !== container {
                container.addSubview(hosting, positioned: .above, relativeTo: glass)
            }
        } else {
            let host = LockHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: size)
            host.autoresizingMask = [.width, .height]
            container.addSubview(host, positioned: .above, relativeTo: glass)
            hosting = host
        }
    }

    private func glassNeedsRebuild(_ view: NSView) -> Bool {
        let style = PanelGlassStyle.current
        let isLiquid = NSStringFromClass(type(of: view)).contains("GlassEffect")
        switch style {
        case .liquid: return !isLiquid
        case .frosted: return isLiquid || !(view is NSVisualEffectView)
        }
    }

    private func makeGlassView(cornerRadius: CGFloat, frame: CGRect) -> NSView {
        let style = PanelGlassStyle.current
        let appearance = BackgroundAppearance.auto()
        let nsAppearance = NSAppearance(
            named: appearance.usesLightGlyphs ? .darkAqua : .aqua
        )

        let view: NSView
        switch style {
        case .frosted:
            let frosted = NSVisualEffectView(frame: frame)
            frosted.material = .hudWindow
            frosted.blendingMode = .behindWindow
            frosted.state = .active
            frosted.appearance = nsAppearance
            view = frosted
            print("[LingoMac] AppKit Frosted Glass (hudWindow)")
        case .liquid:
            if let glassType = NSClassFromString("NSGlassEffectView") as? NSView.Type {
                let glass = glassType.init(frame: frame)
                glass.setValue(cornerRadius, forKey: "cornerRadius")
                setVariant(on: glass, value: 11)
                let tint = NSView(frame: .zero)
                tint.wantsLayer = true
                tint.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.04).cgColor
                glass.setValue(tint, forKey: "contentView")
                glass.appearance = nsAppearance
                view = glass
                print("[LingoMac] AppKit Liquid Glass variant=11")
            } else {
                let fallback = NSVisualEffectView(frame: frame)
                fallback.material = .underWindowBackground
                fallback.blendingMode = .behindWindow
                fallback.state = .active
                fallback.appearance = nsAppearance
                view = fallback
                print("[LingoMac] Liquid unavailable — frosted fallback")
            }
        }
        applyRoundedMask(to: view, radius: cornerRadius)
        return view
    }

    private func applyRoundedMask(to view: NSView, radius: CGFloat) {
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.layer?.cornerCurve = .continuous
        if let glass = view as? NSView, glass.responds(to: NSSelectorFromString("setCornerRadius:")) {
            // NSGlassEffectView also has its own cornerRadius key.
            glass.setValue(radius, forKey: "cornerRadius")
        }
    }

    private func setVariant(on object: AnyObject, value: Int) {
        let sel = NSSelectorFromString("set_variant:")
        guard let method = class_getInstanceMethod(object_getClass(object), sel) else { return }
        typealias Imp = @convention(c) (AnyObject, Selector, Int) -> Void
        unsafeBitCast(method_getImplementation(method), to: Imp.self)(object, sel, value)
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
        window.ignoresMouseEvents = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.animationBehavior = .none
        lockWindow = window
        return window
    }

    private func installLocalEscapeMonitor() {
        removeLocalEscapeMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.hidePreview()
                NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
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
                Task { @MainActor in
                    self?.hidePreview()
                    NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
                }
            }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let cmd = event.modifierFlags.contains(.command)
            let shift = event.modifierFlags.contains(.shift)
            if cmd, shift, event.keyCode == 37 {
                self?.hidePreview()
                NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
                return nil
            }
            return event
        }
    }
}

/// Passes clicks through outside the card while collapsed (password field stays usable).
private final class OverlayContainerView: NSView {
    var cardOnlyHits = true
    var cardRect: CGRect = .zero

    override var isFlipped: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if cardOnlyHits, !cardRect.contains(point) {
            return nil
        }
        return super.hitTest(point)
    }
}

private final class LockHostingView: NSHostingView<AnyView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { true }
}

private final class EscapePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

extension Notification.Name {
    static let lingoForceHideOverlay = Notification.Name("lingo.forceHideOverlay")
}
