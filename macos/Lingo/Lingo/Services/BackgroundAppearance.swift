import AppKit
import SwiftUI

enum WidgetAppearance: String, CaseIterable {
    case dark
    case light

    var usesLightGlyphs: Bool { self == .dark }

    var materialColorScheme: ColorScheme {
        usesLightGlyphs ? .dark : .light
    }

    func primary(opacity: Double = 1) -> Color {
        (usesLightGlyphs ? Color.white : Color.black).opacity(opacity)
    }

    var contentShadow: Color {
        usesLightGlyphs ? Color.black.opacity(0.35) : Color.white.opacity(0.5)
    }

    var scrim: Color {
        usesLightGlyphs ? Color.black.opacity(0.18) : Color.white.opacity(0.22)
    }

    var progressTrack: Color { primary(opacity: 0.16) }
    var progressFill: Color { primary(opacity: 0.92) }
    var stroke: Color { primary(opacity: 0.14) }
    var artPlaceholder: Color { primary(opacity: 0.10) }
    var cardShadow: Color {
        usesLightGlyphs ? Color.black.opacity(0.30) : Color.black.opacity(0.18)
    }
}

enum BackgroundAppearance {
    private static var cached: (value: WidgetAppearance, wallURL: URL?, at: CFAbsoluteTime)?
    private static let cacheTTL: CFAbsoluteTime = 8

    /// Cached — wallpaper decode on every SwiftUI tick was a major jitter source.
    static func auto(artwork: NSImage? = nil) -> WidgetAppearance {
        let wallURL = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        let now = CFAbsoluteTimeGetCurrent()
        if let cached,
           cached.wallURL == wallURL,
           now - cached.at < cacheTTL {
            return cached.value
        }

        // Prefer dark (white text): frosted glass over a dark desk/lock reads black-on-black
        // if we wrongly pick `.light` from a bright average or system aqua.
        let value: WidgetAppearance
        if let wall = wallpaperLuminance(url: wallURL) {
            value = wall > 0.64 ? .light : .dark
        } else if let artwork, let lum = averageLuminance(of: artwork) {
            value = lum > 0.62 ? .light : .dark
        } else {
            value = .dark
        }
        cached = (value, wallURL, now)
        return value
    }

    static func invalidateCache() {
        cached = nil
    }

    private static func wallpaperLuminance(url: URL?) -> CGFloat? {
        guard let url, let image = NSImage(contentsOf: url) else { return nil }
        return averageLuminance(of: image)
    }

    private static func averageLuminance(of image: NSImage) -> CGFloat? {
        let target = NSSize(width: 24, height: 24)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(target.width),
            pixelsHigh: Int(target.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .low
        image.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.bitmapData else { return nil }
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        let bpp = max(rep.bitsPerPixel / 8, 4)
        var total: CGFloat = 0
        var count: CGFloat = 0
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * rep.bytesPerRow) + (x * bpp)
                let r = CGFloat(data[i]) / 255
                let g = CGFloat(data[i + 1]) / 255
                let b = CGFloat(data[i + 2]) / 255
                total += 0.2126 * r + 0.7152 * g + 0.0722 * b
                count += 1
            }
        }
        guard count > 0 else { return nil }
        return total / count
    }
}
