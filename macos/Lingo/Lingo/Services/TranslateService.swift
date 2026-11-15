import Foundation

actor TranslateService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 6
        config.httpAdditionalHeaders = [
            "User-Agent": "LingoMac/1.0",
            "Accept": "application/json",
        ]
        return URLSession(configuration: config)
    }()

    private var cache: [String: String] = [:]
    private var loaded = false
    private var dirty = false
    private var saveTask: Task<Void, Never>?

    private let maxEntries = 80_000
    private let maxBytes = 24 * 1024 * 1024
    private let cacheURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("LingoMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("translation-cache.json")
    }()

    func translate(lines: [String], direction: TranslateDirection) async -> [String] {
        await translate(lines: lines, direction: direction, onPartial: nil)
    }

    /// Parallel translate; `onPartial` fires as each line lands so UI can fill in live.
    func translate(
        lines: [String],
        direction: TranslateDirection,
        onPartial: (@Sendable (Int, String) async -> Void)?
    ) async -> [String] {
        guard direction != .none else {
            return Array(repeating: "", count: lines.count)
        }
        await ensureLoaded()
        let pair = langPair(direction)
        var result = Array(repeating: "", count: lines.count)
        var wrote = false

        await withTaskGroup(of: (Int, String, Bool).self) { group in
            let limit = 6
            var nextIndex = 0
            var inFlight = 0

            func enqueue() {
                while inFlight < limit, nextIndex < lines.count {
                    let index = nextIndex
                    let line = lines[index]
                    nextIndex += 1
                    inFlight += 1
                    group.addTask {
                        let (text, fromNetwork) = await self.translateOne(line, pair: pair)
                        return (index, text, fromNetwork)
                    }
                }
            }

            enqueue()
            for await (index, text, fromNetwork) in group {
                if Task.isCancelled { break }
                result[index] = text
                if fromNetwork { wrote = true }
                if let onPartial, !text.isEmpty {
                    await onPartial(index, text)
                }
                inFlight -= 1
                enqueue()
            }
        }

        if wrote { scheduleSave() }
        return result
    }

    private func langPair(_ direction: TranslateDirection) -> (source: String, target: String, myMemory: String) {
        switch direction {
        case .enToRu: return ("en", "ru", "en|ru")
        case .ruToEn: return ("ru", "en", "ru|en")
        case .none: return ("en", "en", "en|en")
        }
    }

    private func translateOne(
        _ text: String,
        pair: (source: String, target: String, myMemory: String)
    ) async -> (String, Bool) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", false) }
        let key = "\(pair.myMemory)||\(trimmed)"
        if let cached = cache[key] { return (cached, false) }

        let q = String(trimmed.prefix(450))
        // Google GTX often 429s; prefer MyMemory/Lingva first.
        let providers: [() async -> String?] = [
            { await self.myMemory(q, langpair: pair.myMemory) },
            { await self.lingva(q, source: pair.source, target: pair.target) },
            { await self.googleGTX(q, source: pair.source, target: pair.target) },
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

    private func ensureLoaded() async {
        guard !loaded else { return }
        loaded = true
        guard FileManager.default.fileExists(atPath: cacheURL.path) else { return }
        if let data = try? Data(contentsOf: cacheURL),
           let decoded = try? JSONDecoder().decode([String: String].self, from: data) {
            cache = decoded
        }
    }

    private func scheduleSave() {
        guard dirty else { return }
        saveTask?.cancel()
        saveTask = Task {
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
            while data.count > maxBytes, cache.count > 1_000 {
                let drop = max(cache.count / 5, 500)
                for key in cache.keys.prefix(drop) { cache.removeValue(forKey: key) }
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
        for key in cache.keys.prefix(overflow) { cache.removeValue(forKey: key) }
        dirty = true
    }

    private func myMemory(_ q: String, langpair: String) async -> String? {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")!
        components.queryItems = [
            URLQueryItem(name: "q", value: q),
            URLQueryItem(name: "langpair", value: langpair),
        ]
        guard let url = components.url else { return nil }
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            let decoded = try JSONDecoder().decode(MyMemoryResponse.self, from: data)
            if let status = decoded.responseStatus, status != 200 { return nil }
            let text = decoded.responseData?.translatedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty { return nil }
            if text.uppercased().contains("MYMEMORY WARNING") { return nil }
            if text.uppercased().contains("QUERY LENGTH LIMIT") { return nil }
            return text
        } catch {
            return nil
        }
    }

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
            guard let http = response as? HTTPURLResponse else { return nil }
            if http.statusCode == 429 { return nil }
            guard (200..<300).contains(http.statusCode) else { return nil }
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

    private func lingva(_ q: String, source: String, target: String) async -> String? {
        let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? q
        let hosts = ["https://lingva.ml", "https://lingva.thedaviddelta.com"]
        for host in hosts {
            guard let url = URL(string: "\(host)/api/v1/\(source)/\(target)/\(encoded)") else { continue }
            do {
                let (data, response) = try await session.data(from: url)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { continue }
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
    struct ResponseData: Decodable { let translatedText: String? }
    let responseData: ResponseData?
    let responseStatus: Int?
}

private struct LingvaResponse: Decodable {
    let translation: String?
}
