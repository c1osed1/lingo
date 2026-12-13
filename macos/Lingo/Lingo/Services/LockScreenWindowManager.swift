import AppKit
import CoreGraphics
import ObjectiveC
import QuartzCore
import SkyLightWindow
import SwiftUI

/// Preview = compact floating card; expand = real macOS fullscreen Space.
/// Lock = SkyLight card; expand = in-place inside the same lock window (no second overlay).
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

    /// Desktop-only Space fullscreen window (never used on lock screen).
    private var expandWindow: NSWindow?
    private var expandHosting: NSHostingView<AnyView>?
    private lazy var expandBridge = ExpandWindowBridge(owner: self)

    private var keyMonitor: Any?
    private var globalKillMonitor: Any?
    private var overlayExpanded = false
    private var expandFromLock = false
    private var restoreAccessoryPolicy = false
    private var exitingDesktopFullscreen = false
    /// While desktop Space is up, never resurrect the mini preview card.
    private var parkPreviewForDesktopExpand = false
    /// SkyLight swallows clicks even when hitTest returns nil — toggle ignoresMouseEvents instead.
    private var lockPassthroughTimer: Timer?

    private let cardCorner: CGFloat = 36

    var previewIsVisible: Bool {
        guard let previewWindow else { return false }
        return previewWindow.isVisible && previewWindow.alphaValue > 0.01
    }

    var lockIsVisible: Bool {
        guard let lockWindow else { return false }
        return lockWindow.isVisible && lockWindow.alphaValue > 0.01
    }

    var expandIsVisible: Bool {
        if expandFromLock { return overlayExpanded }
        guard let expandWindow else { return false }
        if expandWindow.styleMask.contains(.fullScreen) { return true }
        return expandWindow.isVisible && expandWindow.alphaValue > 0.01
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
        rebuildGlass(for: &previewGlass, hosting: previewHosting, window: previewWindow, mode: .previewCard)
        rebuildGlass(for: &lockGlass, hosting: lockHosting, window: lockWindow, mode: .lockBand)
    }

    private enum GlassMode {
        case previewCard
        case lockBand
    }

    private func rebuildGlass(
        for glass: inout NSView?,
        hosting: NSHostingView<AnyView>?,
        window: NSWindow?,
        mode: GlassMode
    ) {
        guard let window, let container = window.contentView else { return }
        let size = container.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let wasHidden = glass?.isHidden ?? false
        glass?.removeFromSuperview()
        let frame = glassFrame(in: size, mode: mode)
        let g = makeGlassView(cornerRadius: cardCorner, frame: frame, forceDark: mode == .lockBand)
        g.isHidden = wasHidden
        g.alphaValue = wasHidden ? 0 : 1
        container.addSubview(g, positioned: .below, relativeTo: hosting)
        glass = g
        if mode == .lockBand {
            updateLockHitTesting(in: container, size: size)
        }
    }

    func showPreview(rootView: some View) {
        dismissDesktopExpand(restorePreview: false)
        collapseLockInPlace()
        hideLockWindowOnly()
        parkPreviewForDesktopExpand = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else {
            try? "showPreview: no NSScreen\n".write(toFile: "/tmp/lingo-boot.log", atomically: true, encoding: .utf8)
            return
        }

        let frame = previewCardWindowFrame(on: screen)
        let window = ensurePreviewWindow(frame: frame)
        applyCard(
            rootView,
            to: &previewHosting,
            glass: &previewGlass,
            window: window,
            size: frame.size,
            mode: .previewCard
        )
        window.setFrame(frame, display: true)
        window.alphaValue = 1
        window.orderFrontRegardless()
        window.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installLocalEscapeMonitor()
        overlayExpanded = false
        expandFromLock = false
    }

    func showLock(rootView: some View) {
        dismissDesktopExpand(restorePreview: false)
        hidePreviewWindowOnly()
        parkPreviewForDesktopExpand = false
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        let frame = screen.frame
        let window = ensureLockWindow(frame: frame)
        applyCard(
            rootView,
            to: &lockHosting,
            glass: &lockGlass,
            window: window,
            size: frame.size,
            mode: .lockBand
        )
        applyLockExpandedChrome(false)
        window.setFrame(frame, display: true)

        if !lockDelegated {
            SkyLightOperator.shared.delegateWindow(window)
            lockDelegated = true
        }

        // Mini card only: pass clicks through password field / clock until cursor is on the card.
        window.ignoresMouseEvents = true
        window.alphaValue = 1
        window.orderFrontRegardless()
        overlayExpanded = false
        expandFromLock = false
        startLockPassthroughMonitor()
    }

    func updatePreview(rootView: some View) { _ = rootView }
    func updateLock(rootView: some View) { _ = rootView }

    func hidePreview() {
        removeLocalEscapeMonitor()
        dismissDesktopExpand(restorePreview: false)
        parkPreviewForDesktopExpand = false
        hidePreviewWindowOnly()
    }

    func hideLock() {
        // Unlock / disable: tear down lock UI without resurrecting preview or expand.
        stopLockPassthroughMonitor()
        collapseLockInPlace()
        dismissDesktopExpand(restorePreview: false)
        parkPreviewForDesktopExpand = false
        hideLockWindowOnly()
        overlayExpanded = false
        expandFromLock = false
    }

    func hideAll() {
        stopLockPassthroughMonitor()
        parkPreviewForDesktopExpand = false
        dismissDesktopExpand(restorePreview: false)
        collapseLockInPlace()
        hidePreviewWindowOnly()
        hideLockWindowOnly()
        overlayExpanded = false
        expandFromLock = false
        NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
    }

    /// Preview → desktop Space fullscreen. Lock → in-place expand in the same SkyLight window.
    func setOverlayExpanded(_ expanded: Bool, expandRoot: AnyView? = nil, fromLock: Bool = false) {
        overlayExpanded = expanded
        if fromLock {
            setLockInPlaceExpanded(expanded, root: expandRoot)
            return
        }
        if expanded {
            guard let expandRoot else { return }
            showDesktopExpand(rootView: expandRoot)
        } else {
            dismissDesktopExpand(restorePreview: true)
        }
    }

    private func setLockInPlaceExpanded(_ expanded: Bool, root: AnyView?) {
        expandFromLock = expanded
        // Never open a second SkyLight window for lock expand.
        dismissDesktopExpand(restorePreview: false)
        if let root, let lockHosting {
            lockHosting.rootView = root
        }
        applyLockExpandedChrome(expanded)
        lockWindow?.alphaValue = 1
        lockWindow?.orderFrontRegardless()
        if expanded {
            installLocalEscapeMonitor()
        }
    }

    private func collapseLockInPlace() {
        guard expandFromLock || overlayExpanded else {
            applyLockExpandedChrome(false)
            return
        }
        expandFromLock = false
        applyLockExpandedChrome(false)
    }

    private func applyLockExpandedChrome(_ expanded: Bool) {
        lockGlass?.isHidden = expanded
        lockGlass?.alphaValue = expanded ? 0 : 1
        guard let container = lockWindow?.contentView as? OverlayContainerView else { return }
        let size = container.bounds.size
        if expanded {
            container.cardOnlyHits = false
            container.cardRect = CGRect(origin: .zero, size: size)
            lockWindow?.ignoresMouseEvents = false
            stopLockPassthroughMonitor()
        } else {
            updateLockHitTesting(in: container, size: size)
            startLockPassthroughMonitor()
        }
    }

    private func startLockPassthroughMonitor() {
        stopLockPassthroughMonitor()
        guard lockWindow != nil else { return }
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateLockPassthrough() }
        }
        RunLoop.main.add(timer, forMode: .common)
        lockPassthroughTimer = timer
        updateLockPassthrough()
    }

    private func stopLockPassthroughMonitor() {
        lockPassthroughTimer?.invalidate()
        lockPassthroughTimer = nil
    }

    /// WindowServer ignores contentView hitTest on shield windows — flip ignoresMouseEvents
    /// so only the mini card eats clicks; password field / rest of lock stay usable.
    private func updateLockPassthrough() {
        guard let window = lockWindow, window.isVisible, window.alphaValue > 0.01 else {
            stopLockPassthroughMonitor()
            return
        }
        if expandFromLock {
            if window.ignoresMouseEvents { window.ignoresMouseEvents = false }
            return
        }
        guard let container = window.contentView as? OverlayContainerView, container.cardOnlyHits else {
            window.ignoresMouseEvents = false
            return
        }
        let mouse = window.mouseLocationOutsideOfEventStream
        let overCard = container.cardRect.insetBy(dx: -6, dy: -6).contains(mouse)
        let ignore = !overCard
        if window.ignoresMouseEvents != ignore {
            window.ignoresMouseEvents = ignore
        }
    }

    private func showDesktopExpand(rootView: AnyView) {
        expandFromLock = false
        exitingDesktopFullscreen = false
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }

        parkPreviewForDesktopExpand = true
        hidePreviewWindowOnly()

        let starter = desktopExpandStarterFrame(on: screen)
        let window = ensureDesktopExpandWindow(frame: starter)
        applyExpand(rootView, window: window, size: starter.size)
        window.setFrame(starter, display: true)

        if NSApp.activationPolicy() != .regular {
            restoreAccessoryPolicy = true
            NSApp.setActivationPolicy(.regular)
        }
        window.alphaValue = 1
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        if !window.styleMask.contains(.fullScreen) {
            window.toggleFullScreen(nil)
        }
        installLocalEscapeMonitor()
    }

    private func dismissDesktopExpand(restorePreview: Bool) {
        parkPreviewForDesktopExpand = false
        guard let expandWindow else {
            if restorePreview { restoreParkedPreview() }
            restoreAccessoryIfNeeded()
            if !expandFromLock { overlayExpanded = false }
            return
        }
        if expandWindow.styleMask.contains(.fullScreen) {
            exitingDesktopFullscreen = true
            // finish in windowDidExitFullScreen — still restore preview there if requested
            pendingRestorePreviewAfterDesktopExit = restorePreview
            expandWindow.toggleFullScreen(nil)
            return
        }
        tearDownDesktopExpandWindow()
        if !expandFromLock { overlayExpanded = false }
        restoreAccessoryIfNeeded()
        if restorePreview { restoreParkedPreview() }
    }

    private var pendingRestorePreviewAfterDesktopExit = false

    fileprivate func handleDesktopFullscreenDidExit() {
        let shouldRestore = pendingRestorePreviewAfterDesktopExit || exitingDesktopFullscreen || overlayExpanded
        exitingDesktopFullscreen = false
        pendingRestorePreviewAfterDesktopExit = false
        tearDownDesktopExpandWindow()
        overlayExpanded = false
        expandFromLock = false
        restoreAccessoryIfNeeded()
        if shouldRestore {
            restoreParkedPreview()
        }
        NotificationCenter.default.post(name: .lingoCollapseOverlay, object: nil)
    }

    fileprivate func handleDesktopExpandClose() {
        pendingRestorePreviewAfterDesktopExit = false
        exitingDesktopFullscreen = false
        tearDownDesktopExpandWindow()
        overlayExpanded = false
        expandFromLock = false
        parkPreviewForDesktopExpand = false
        restoreAccessoryIfNeeded()
        restoreParkedPreview()
        NotificationCenter.default.post(name: .lingoCollapseOverlay, object: nil)
    }

    private func tearDownDesktopExpandWindow() {
        expandWindow?.delegate = nil
        expandWindow?.orderOut(nil)
        expandWindow?.alphaValue = 0
        expandHosting = nil
    }

    private func restoreAccessoryIfNeeded() {
        if restoreAccessoryPolicy {
            NSApp.setActivationPolicy(.accessory)
            restoreAccessoryPolicy = false
        }
    }

    private func restoreParkedPreview() {
        parkPreviewForDesktopExpand = false
        guard let previewWindow else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        if let screen {
            previewWindow.setFrame(previewCardWindowFrame(on: screen), display: true)
        }
        previewWindow.alphaValue = 1
        previewWindow.orderFrontRegardless()
        previewWindow.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        installLocalEscapeMonitor()
    }

    private func hidePreviewWindowOnly() {
        previewWindow?.orderOut(nil)
        previewWindow?.alphaValue = 0
    }

    private func hideLockWindowOnly() {
        stopLockPassthroughMonitor()
        lockWindow?.ignoresMouseEvents = true
        lockWindow?.orderOut(nil)
        lockWindow?.alphaValue = 0
    }

    /// Used by LyricsController.refreshOverlay — don’t resurrect mini card over Space FS.
    var shouldKeepPreviewParked: Bool { parkPreviewForDesktopExpand || expandIsVisible }

    private func desktopExpandStarterFrame(on screen: NSScreen) -> CGRect {
        let vf = screen.visibleFrame
        let size = CGSize(width: min(1100, vf.width * 0.82), height: min(720, vf.height * 0.82))
        return CGRect(
            x: vf.midX - size.width / 2,
            y: vf.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    private func previewCardWindowFrame(on screen: NSScreen) -> CGRect {
        let card = LyricsOverlayView.panelSize
        let vf = screen.visibleFrame
        return CGRect(
            x: vf.midX - card.width / 2,
            y: vf.midY - card.height / 2,
            width: card.width,
            height: card.height
        )
    }

    private func glassFrame(in size: CGSize, mode: GlassMode) -> CGRect {
        switch mode {
        case .previewCard:
            return CGRect(origin: .zero, size: size)
        case .lockBand:
            return centeredLockCardFrame(in: size)
        }
    }

    private func centeredLockCardFrame(in size: CGSize) -> CGRect {
        let card = LyricsOverlayView.panelSize
        let originY = size.height / 2 - card.height - LyricsOverlayView.lockDownshift
        let y = min(max(originY, 170), size.height - card.height - 140)
        return CGRect(
            x: (size.width - card.width) / 2,
            y: y,
            width: card.width,
            height: card.height
        )
    }

    private func updateLockHitTesting(in container: NSView, size: CGSize) {
        guard let overlay = container as? OverlayContainerView else { return }
        overlay.cardOnlyHits = true
        overlay.cardRect = centeredLockCardFrame(in: size)
    }

    private func applyCard(
        _ rootView: some View,
        to hosting: inout NSHostingView<AnyView>?,
        glass: inout NSView?,
        window: NSWindow,
        size: CGSize,
        mode: GlassMode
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
        container.frame = CGRect(origin: .zero, size: size)
        switch mode {
        case .previewCard:
            container.cardOnlyHits = false
            container.cardRect = CGRect(origin: .zero, size: size)
        case .lockBand:
            updateLockHitTesting(in: container, size: size)
        }

        let gFrame = glassFrame(in: size, mode: mode)
        let forceDark = mode == .lockBand
        if glass == nil {
            let g = makeGlassView(cornerRadius: cardCorner, frame: gFrame, forceDark: forceDark)
            container.addSubview(g, positioned: .below, relativeTo: nil)
            glass = g
        } else if let g = glass {
            if glassNeedsRebuild(g) {
                g.removeFromSuperview()
                let rebuilt = makeGlassView(cornerRadius: cardCorner, frame: gFrame, forceDark: forceDark)
                container.addSubview(rebuilt, positioned: .below, relativeTo: hosting)
                glass = rebuilt
            } else {
                g.frame = gFrame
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

    private func applyExpand(_ rootView: AnyView, window: NSWindow, size: CGSize) {
        let container: NSView
        if let existing = window.contentView {
            container = existing
            container.frame = CGRect(origin: .zero, size: size)
            container.autoresizingMask = [.width, .height]
        } else {
            let built = NSView(frame: CGRect(origin: .zero, size: size))
            built.wantsLayer = true
            built.autoresizingMask = [.width, .height]
            window.contentView = built
            container = built
        }

        if let expandHosting {
            expandHosting.rootView = rootView
            expandHosting.frame = container.bounds
            expandHosting.autoresizingMask = [.width, .height]
            if expandHosting.superview !== container {
                container.addSubview(expandHosting)
            }
        } else {
            let host = LockHostingView(rootView: rootView)
            host.frame = container.bounds
            host.autoresizingMask = [.width, .height]
            container.addSubview(host)
            expandHosting = host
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

    private func makeGlassView(cornerRadius: CGFloat, frame: CGRect, forceDark: Bool = false) -> NSView {
        let style = PanelGlassStyle.current
        // Lock card always darkAqua — wallpaper auto often picks `.light` and paints black text
        // on dark frosted glass (black-on-black).
        let appearance: WidgetAppearance = forceDark ? .dark : BackgroundAppearance.auto()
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
        if glassRespondsToCornerRadius(view) {
            view.setValue(radius, forKey: "cornerRadius")
        }
    }

    private func glassRespondsToCornerRadius(_ view: NSView) -> Bool {
        view.responds(to: NSSelectorFromString("setCornerRadius:"))
    }

    private func setVariant(on object: AnyObject, value: Int) {
        let sel = NSSelectorFromString("set_variant:")
        guard let method = class_getInstanceMethod(object_getClass(object), sel) else { return }
        typealias Imp = @convention(c) (AnyObject, Selector, Int) -> Void
        unsafeBitCast(method_getImplementation(method), to: Imp.self)(object, sel, value)
    }

    private func ensurePreviewWindow(frame: NSRect) -> NSWindow {
        if let previewWindow {
            previewWindow.setFrame(frame, display: false)
            return previewWindow
        }

        let window = EscapePanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.ignoresMouseEvents = false
        window.level = .floating
        // No fullScreenAuxiliary — otherwise the mini card floats over Space fullscreen.
        window.collectionBehavior = [.canJoinAllSpaces, .transient]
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

    private func ensureDesktopExpandWindow(frame: NSRect) -> NSWindow {
        if let expandWindow { return expandWindow }

        let window = ExpandSpaceWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Lingo"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = true
        window.backgroundColor = .black
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.ignoresMouseEvents = false
        window.level = .normal
        window.collectionBehavior = [.fullScreenPrimary, .managed]
        window.animationBehavior = .default
        window.minSize = NSSize(width: 640, height: 400)
        window.delegate = expandBridge
        expandWindow = window
        return window
    }

    private func installLocalEscapeMonitor() {
        removeLocalEscapeMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                guard let self else { return nil }
                if self.expandFromLock || (self.overlayExpanded && self.lockIsVisible) {
                    // Controller remounts compact lock root via lingoCollapseOverlay.
                    NotificationCenter.default.post(name: .lingoCollapseOverlay, object: nil)
                } else if self.overlayExpanded || self.expandIsVisible {
                    self.dismissDesktopExpand(restorePreview: true)
                    NotificationCenter.default.post(name: .lingoCollapseOverlay, object: nil)
                } else {
                    self.hidePreview()
                    NotificationCenter.default.post(name: .lingoForceHideOverlay, object: nil)
                }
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
                    self?.hideAll()
                }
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

private final class ExpandSpaceWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class ExpandWindowBridge: NSObject, NSWindowDelegate {
    weak var owner: LockScreenWindowManager?

    init(owner: LockScreenWindowManager) {
        self.owner = owner
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        Task { @MainActor in
            self.owner?.handleDesktopFullscreenDidExit()
        }
    }

    func windowWillClose(_ notification: Notification) {
        Task { @MainActor in
            self.owner?.handleDesktopExpandClose()
        }
    }
}

extension Notification.Name {
    static let lingoForceHideOverlay = Notification.Name("lingo.forceHideOverlay")
    static let lingoCollapseOverlay = Notification.Name("lingo.collapseOverlay")
}
