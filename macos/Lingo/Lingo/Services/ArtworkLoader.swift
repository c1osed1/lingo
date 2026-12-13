import AppKit
import CoreImage
import Foundation

/// Spotify `i.scdn.co` often fails TLS — chain: direct URL → oEmbed CDN → Deezer → iTunes.
enum ArtworkLoader {
    struct CachedArt {
        let image: NSImage
        let blurred: NSImage?
    }

    private static let cacheLock = NSLock()
    private static var memory: [String: CachedArt] = [:]
    private static let maxCacheEntries = 24

    static func cacheKey(artist: String, title: String, trackID: String?) -> String {
        "\(artist)|\(title)|\(trackID ?? "")"
    }

    static func cached(for key: String) -> CachedArt? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return memory[key]
    }

    static func store(_ image: NSImage, blurred: NSImage?, for key: String) {
        cacheLock.lock()
        memory[key] = CachedArt(image: image, blurred: blurred)
        if memory.count > maxCacheEntries {
            for drop in memory.keys.prefix(memory.count - maxCacheEntries) {
                memory.removeValue(forKey: drop)
            }
        }
        cacheLock.unlock()
    }

    static func load(
        spotifyURL: URL?,
        spotifyTrackID: String?,
        title: String,
        artist: String
    ) async -> NSImage? {
        let key = cacheKey(artist: artist, title: title, trackID: spotifyTrackID)
        if let hit = cached(for: key)?.image {
            return hit
        }
        if let spotifyURL, let image = await download(spotifyURL, timeout: 3) {
            store(image, blurred: nil, for: key)
            return image
        }
        if let id = spotifyTrackID, let url = await oEmbedThumbnail(trackID: id),
           let image = await download(url, timeout: 8) {
            store(image, blurred: nil, for: key)
            return image
        }
        if let url = await deezerCover(title: title, artist: artist),
           let image = await download(url, timeout: 8) {
            store(image, blurred: nil, for: key)
            return image
        }
        if let url = await itunesArtworkURL(title: title, artist: artist),
           let image = await download(url, timeout: 8) {
            store(image, blurred: nil, for: key)
            return image
        }
        return nil
    }

    private static func download(_ url: URL, timeout: TimeInterval) async -> NSImage? {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.setValue("image/*", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                print("[LingoMac] artwork HTTP \(http.statusCode) \(url.host ?? "")")
                return nil
            }
            return NSImage(data: data)
        } catch {
            print("[LingoMac] artwork fail \(url.host ?? ""): \(error.localizedDescription)")
            return nil
        }
    }

    private static func oEmbedThumbnail(trackID: String) async -> URL? {
        let clean = trackID.replacingOccurrences(of: "spotify:track:", with: "")
        guard !clean.isEmpty,
              var components = URLComponents(string: "https://open.spotify.com/oembed")
        else { return nil }
        components.queryItems = [
            URLQueryItem(name: "url", value: "https://open.spotify.com/track/\(clean)"),
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let thumb = json["thumbnail_url"] as? String,
                let thumbURL = URL(string: thumb)
            else { return nil }
            // Keep oEmbed host (`image-cdn-fa.spotifycdn.com`) — `i.scdn.co` often TLS-fails.
            return thumbURL
        } catch {
            print("[LingoMac] oEmbed fail: \(error.localizedDescription)")
            return nil
        }
    }

    private static func deezerCover(title: String, artist: String) async -> URL? {
        let term = "\(artist) \(title)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty,
              var components = URLComponents(string: "https://api.deezer.com/search")
        else { return nil }
        components.queryItems = [URLQueryItem(name: "q", value: term)]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let results = json["data"] as? [[String: Any]],
                let first = results.first,
                let album = first["album"] as? [String: Any]
            else { return nil }
            let cover = (album["cover_xl"] as? String)
                ?? (album["cover_big"] as? String)
                ?? (album["cover_medium"] as? String)
            guard let cover, let coverURL = URL(string: cover) else { return nil }
            return coverURL
        } catch {
            print("[LingoMac] Deezer search fail: \(error.localizedDescription)")
            return nil
        }
    }

    private static func itunesArtworkURL(title: String, artist: String) async -> URL? {
        let term = "\(artist) \(title)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty,
              var components = URLComponents(string: "https://itunes.apple.com/search")
        else { return nil }
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1"),
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard
                let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                let results = json["results"] as? [[String: Any]],
                let first = results.first,
                let art = first["artworkUrl100"] as? String
            else { return nil }
            let hi = art.replacingOccurrences(of: "100x100bb", with: "600x600bb")
            return URL(string: hi)
        } catch {
            print("[LingoMac] iTunes artwork search failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Pre-bake a soft backdrop once. Live SwiftUI `.blur` on a full-screen image tanks lock FPS.
    static func blurredBackdrop(from image: NSImage) async -> NSImage {
        await Task.detached(priority: .userInitiated) {
            let target = NSSize(width: 96, height: 96)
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
            ) else { return image }

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            NSGraphicsContext.current?.imageInterpolation = .medium
            image.draw(
                in: NSRect(origin: .zero, size: target),
                from: .zero,
                operation: .copy,
                fraction: 1
            )
            NSGraphicsContext.restoreGraphicsState()

            guard let cg = rep.cgImage else { return image }
            let ci = CIImage(cgImage: cg)
            let filtered = ci
                .clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 14])
                .cropped(to: ci.extent)
            let context = CIContext(options: [.useSoftwareRenderer: false])
            guard let out = context.createCGImage(filtered, from: filtered.extent) else { return image }
            return NSImage(cgImage: out, size: target)
        }.value
    }
}
