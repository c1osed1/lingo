import AppKit
import ObjectiveC
import SwiftUI

/// Atoll liquid glass. `updateNSView` is intentionally quiet — rewriting `contentView`
/// every SwiftUI tick was SIGTRAP-crashing AppKit layout (`_crashOnException`).
struct LiquidGlassBackground: NSViewRepresentable {
    var variant: Int = 11
    var cornerRadius: CGFloat = 28

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        if let glassType = NSClassFromString("NSGlassEffectView") as? NSView.Type {
            let container = LiquidGlassContainerView(frame: .zero)
            container.translatesAutoresizingMaskIntoConstraints = false

            let glass = glassType.init(frame: .zero)
            glass.translatesAutoresizingMaskIntoConstraints = false
            glass.setValue(cornerRadius, forKey: "cornerRadius")
            Self.setVariant(on: glass, value: variant)

            // Static tint inside glass — never swapped from SwiftUI updates.
            let tint = NSView(frame: .zero)
            tint.wantsLayer = true
            tint.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.04).cgColor
            glass.setValue(tint, forKey: "contentView")

            container.addSubview(glass)
            NSLayoutConstraint.activate([
                glass.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                glass.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                glass.topAnchor.constraint(equalTo: container.topAnchor),
                glass.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])

            container.glassView = glass
            container.scheduleBackdropSetup()
            context.coordinator.variant = variant
            context.coordinator.cornerRadius = cornerRadius
            print("[LingoMac] using NSGlassEffectView variant=\(variant) (static contentView)")
            return container
        }

        print("[LingoMac] NSGlassEffectView missing — underWindowBackground fallback")
        let fallback = NSVisualEffectView()
        fallback.material = .underWindowBackground
        fallback.blendingMode = .behindWindow
        fallback.state = .active
        fallback.wantsLayer = true
        fallback.layer?.cornerRadius = cornerRadius
        fallback.layer?.masksToBounds = true
        fallback.layer?.cornerCurve = .continuous
        return fallback
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        // Only touch private glass when params actually change — never during routine lyric ticks.
        if let container = nsView as? LiquidGlassContainerView, let glass = container.glassView {
            if context.coordinator.cornerRadius != cornerRadius {
                context.coordinator.cornerRadius = cornerRadius
                glass.setValue(cornerRadius, forKey: "cornerRadius")
            }
            if context.coordinator.variant != variant {
                context.coordinator.variant = variant
                Self.setVariant(on: glass, value: variant)
            }
            return
        }
        if let visual = nsView as? NSVisualEffectView,
           context.coordinator.cornerRadius != cornerRadius {
            context.coordinator.cornerRadius = cornerRadius
            visual.layer?.cornerRadius = cornerRadius
        }
    }

    final class Coordinator {
        var variant: Int = 11
        var cornerRadius: CGFloat = 28
    }

    private static func setVariant(on object: AnyObject, value: Int) {
        let sel = NSSelectorFromString("set_variant:")
        guard let method = class_getInstanceMethod(object_getClass(object), sel) else { return }
        typealias Imp = @convention(c) (AnyObject, Selector, Int) -> Void
        let imp = unsafeBitCast(method_getImplementation(method), to: Imp.self)
        imp(object, sel, value)
    }
}

private final class LiquidGlassContainerView: NSView {
    weak var glassView: NSView?

    private var observedBackdropLayers: [CALayer] = []
    private var hasScheduledBackdropSetup = false
    private let windowServerAwareKeyPath = "windowServerAware"
    private let scaleKeyPath = "scale"

    deinit { removeBackdropObservers() }

    override func removeFromSuperview() {
        removeBackdropObservers()
        super.removeFromSuperview()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        scheduleBackdropSetup()
    }

    override func layout() {
        super.layout()
        scheduleBackdropSetup()
    }

    func scheduleBackdropSetup() {
        guard !hasScheduledBackdropSetup else { return }
        hasScheduledBackdropSetup = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.hasScheduledBackdropSetup = false
            self.configureBackdropLayers()
        }
    }

    private func configureBackdropLayers() {
        guard let glassView, let rootLayer = glassView.layer else {
            scheduleBackdropSetup()
            return
        }
        setBackdropProperties(in: rootLayer)
        let layers = collectBackdropLayers(in: rootLayer)
        removeBackdropObservers()
        observedBackdropLayers = layers
        for backdrop in layers {
            backdrop.addObserver(self, forKeyPath: windowServerAwareKeyPath, options: [.new], context: nil)
            backdrop.addObserver(self, forKeyPath: scaleKeyPath, options: [.new], context: nil)
        }
    }

    private func setBackdropProperties(in layer: CALayer) {
        if NSStringFromClass(type(of: layer)).contains("CABackdropLayer") {
            layer.setValue(true, forKey: windowServerAwareKeyPath)
            layer.setValue(1.0, forKey: scaleKeyPath)
        }
        layer.sublayers?.forEach { setBackdropProperties(in: $0) }
    }

    private func collectBackdropLayers(in layer: CALayer) -> [CALayer] {
        var results: [CALayer] = []
        if NSStringFromClass(type(of: layer)).contains("CABackdropLayer") {
            results.append(layer)
        }
        layer.sublayers?.forEach { results.append(contentsOf: collectBackdropLayers(in: $0)) }
        return results
    }

    override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        if keyPath == windowServerAwareKeyPath, change?[.newKey] as? Bool == false {
            configureBackdropLayers()
        } else if keyPath == scaleKeyPath,
                  let layer = object as? CALayer,
                  let newScale = (change?[.newKey] as? NSNumber)?.doubleValue,
                  newScale != 1.0 {
            layer.setValue(1.0, forKey: scaleKeyPath)
        } else {
            super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
        }
    }

    private func removeBackdropObservers() {
        for layer in observedBackdropLayers {
            layer.removeObserver(self, forKeyPath: windowServerAwareKeyPath)
            layer.removeObserver(self, forKeyPath: scaleKeyPath)
        }
        observedBackdropLayers.removeAll()
    }
}
