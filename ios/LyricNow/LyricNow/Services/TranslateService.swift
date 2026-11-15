import Foundation

/// Translates lyric lines with a free-provider chain + persistent cache.
/// MyMemory alone hits daily limits fast — we fall back.
actor TranslateService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpAdditionalHeaders = [
            "User-Agent": "Lingo/1.0 (iOS)",
            "Accept": "application/json",
        ]
        return URLSession(configuration: config)
    }()

    /// In-memory mirror of on-disk cache (loaded once, flushed on writes).
    private var cache: [String: String] = [:]
    private var loaded = false
    private var dirty = false
    private var saveTask: Task<Void, Never>?

    /// ~80 lines/song → tens of thousands of tracks; cap by count + rough size.
    private let maxEntries = 80_000
    private let maxBytes = 24 * 1024 * 1024
    private let cacheURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Lingo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("translation-cache.json")
    }()

    func translate(
        lines: [String],
        direction: TranslateDirection
    ) async -> [String] {
        guard direction != .none else {
            return Array(repeating: "", count: lines.count)
        }

        await ensureLoaded()

        let pair = langPair(direction)
        var result = Array(repeating: "", count: lines.count)
        var wrote = false

        // Serial-ish: MyMemory rate-limits hard if we fan out every line at once.
        for (index, line) in lines.enumerated() {
            if Task.isCancelled { break }
            let (text, fromNetwork) = await translateOne(line, pair: pair)
            result[index] = text
            if fromNetwork { wrote = true }
            if index + 1 < lines.count {
                try? await Task.sleep(nanoseconds: 40_000_000)
            }
        }

        if wrote {
            scheduleSave()
        }
        return result
    }

    private func langPair(_ direction: TranslateDirection) -> (source: String, target: String, myMemory: String) {
        switch direction {
        case .enToRu: return ("en", "ru", "en|ru")
        case .ruToEn: return ("ru", "en", "ru|en")
        case .none: return ("en", "en", "en|en")
        }
    }

    /// Returns (translation, fetchedFromNetwork).
    private func translateOne(
        _ text: String,
        pair: (source: String, target: String, myMemory: String)
    ) async -> (String, Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", false) }

        let key = "\(pair.myMemory)||\(trimmed)"
        if let cached = cache[key] { return (cached, false) }

        let q = String(trimmed.prefix(450))
        let providers: [() async -> String?] = [
            { await self.myMemory(q, langpair: pair.myMemory) },
            { await self.googleGTX(q, source: pair.source, target: pair.target) },
            { await self.lingva(q, source: pair.source, target: pair.target) },
        ]

        for provider in providers {
            if Task.isCancelled { return ("", false) }
            guard let raw = await provider() else { continue }
            let useful = LangDetect.usefulTranslation(original: trimmed, translated: raw) ?? ""
            if useful.isEmpty { continue }
            cache[key] = useful
            dirty = true
            trimIfNeeded()
            return (useful, true)
        }
        return ("", false)
    }

    // MARK: - Disk cache

    private func ensureLoaded() async {
        guard !loaded else { return }
        loaded = true
        // Prefer Application Support; also pick up older Caches file once.
        let legacy = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("lingo-translation-cache.json")
        let candidates = [cacheURL, legacy].compactMap { $0 }
        for url in candidates {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            do {
                let data = try Data(contentsOf: url)
                cache = try JSONDecoder().decode([String: String].self, from: data)
                if url != cacheURL {
                    dirty = true
                    persist()
                    try? FileManager.default.removeItem(at: url)
                }
                return
            } catch {
                continue
            }
        }
    }

    private func scheduleSave() {
        guard dirty else { return }
        saveTask?.cancel()
        saveTask = Task {
            // Coalesce rapid track changes into one write.
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            await persist()
        }
    }

    private func persist() {
        guard dirty else { return }
        dirty = false
        trimIfNeeded()
        do {
            var data = try JSONEncoder().encode(cache)
            // If somehow huge, shed oldest-ish keys until under budget.
            while data.count > maxBytes, cache.count > 1_000 {
                let drop = max(cache.count / 5, 500)
                for key in cache.keys.prefix(drop) {
                    cache.removeValue(forKey: key)
                }
                data = try JSONEncoder().encode(cache)
            }
            try data.write(to: cacheURL, options: [.atomic])
        } catch {
            dirty = true
        }
    }

    private func trimIfNeeded() {
        guard cache.count > maxEntries else { return }
        let overflow = cache.count - maxEntries
        for key in cache.keys.prefix(overflow) {
            cache.removeValue(forKey: key)
        }
        dirty = true
    }

    // MARK: - Providers

    /// Free tier ≈ 5k chars/day anonymous; returns WARNING text when exhausted.
    private func myMemory(_ q: String, langpair: String) async -> String? {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "langpair", value: langpair),
        ]
        guard let url = components.url else { return nil }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(MyMemoryResponse.self, from: data)
            if let status = decoded.responseStatus, status != 200 { return nil }
            let text = decoded.responseData?.translatedText?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty { return nil }
            if text.uppercased().contains("MYMEMORY WARNING") { return nil }
            if text.uppercased().contains("QUERY LENGTH LIMIT") { return nil }
            return text
        } catch {
            return nil
        }
    }

    /// Unofficial Google translate endpoint (same family many open clients use).
    private func googleGTX(_ q: String, source: String, target: String) async -> String? {
        var components = URLComponents(string: "https://translate.googleapis.com/translate_a/single")!
        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: source),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: q),
        ]
        guard let url = components.url else { return nil }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            // Response shape: [[["translated","original",...],...],...]
            guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
                  let outer = root.first as? [Any] else { return nil }
            var parts: [String] = []
            for item in outer {
                guard let row = item as? [Any], let piece = row.first as? String else { continue }
                parts.append(piece)
            }
            let joined = parts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
            return joined.isEmpty ? nil : joined
        } catch {
            return nil
        }
    }

    /// Lingva front-end API (Google under the hood on public instances).
    private func lingva(_ q: String, source: String, target: String) async -> String? {
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? q
        let hosts = [
            "https://lingva.ml",
            "https://lingva.thedaviddelta.com",
        ]
        for host in hosts {
            guard let url = URL(string: "\(host)/api/v1/\(source)/\(target)/\(encoded)") else { continue }
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    continue
                }
                let decoded = try JSONDecoder().decode(LingvaResponse.self, from: data)
                let text = decoded.translation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !text.isEmpty { return text }
            } catch {
                continue
            }
        }
        return nil
    }
}

private struct MyMemoryResponse: Decodable {
    struct ResponseData: Decodable {
        let translatedText: String?
    }
    let responseData: ResponseData?
    let responseStatus: Int?
}

private struct LingvaResponse: Decodable {
    let translation: String?
}
