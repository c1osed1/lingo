import Foundation

/// Fast path: Yandex + Google **batch**. Slow path: per-line MyMemory / Lingva.
actor TranslateService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 7
        config.httpAdditionalHeaders = [
            "User-Agent": "Lingo/1.1 (iOS)",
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
    private let batchSize = 16
    private let cacheURL: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Lingo", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("translation-cache.json")
    }()

    func translate(lines: [String], direction: TranslateDirection) async -> [String] {
        await translate(lines: lines, direction: direction, onPartial: nil)
    }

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
        var pending: [(index: Int, text: String)] = []
        var wrote = false

        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = "\(pair.myMemory)||\(trimmed)"
            if let cached = cache[key] {
                result[index] = cached
                if let onPartial { await onPartial(index, cached) }
            } else {
                pending.append((index, trimmed))
            }
        }

        var still: [(index: Int, text: String)] = []
        for chunk in pending.chunked(into: batchSize) {
            if Task.isCancelled { break }
            if let translated = await yandexBatch(chunk.map(\.text), source: pair.source, target: pair.target),
               translated.count == chunk.count {
                for (offset, item) in chunk.enumerated() {
                    let useful = LangDetect.usefulTranslation(
                        original: item.text,
                        translated: translated[offset]
                    ) ?? ""
                    guard !useful.isEmpty else {
                        still.append(item)
                        continue
                    }
                    cache["\(pair.myMemory)||\(item.text)"] = useful
                    dirty = true
                    wrote = true
                    result[item.index] = useful
                    if let onPartial { await onPartial(item.index, useful) }
                }
            } else {
                still.append(contentsOf: chunk)
            }
        }

        pending = still
        still = []
        for chunk in pending.chunked(into: batchSize) {
            if Task.isCancelled { break }
            if let translated = await googleGTXBatch(chunk.map(\.text), source: pair.source, target: pair.target),
               translated.count == chunk.count {
                for (offset, item) in chunk.enumerated() {
                    let useful = LangDetect.usefulTranslation(
                        original: item.text,
                        translated: translated[offset]
                    ) ?? ""
                    guard !useful.isEmpty else {
                        still.append(item)
                        continue
                    }
                    cache["\(pair.myMemory)||\(item.text)"] = useful
                    dirty = true
                    wrote = true
                    result[item.index] = useful
                    if let onPartial { await onPartial(item.index, useful) }
                }
            } else {
                still.append(contentsOf: chunk)
            }
        }

        if !still.isEmpty {
            await withTaskGroup(of: (Int, String, Bool).self) { group in
                let limit = 8
                var next = 0
                var inFlight = 0

                func enqueue() {
                    while inFlight < limit, next < still.count {
                        let item = still[next]
                        next += 1
                        inFlight += 1
                        group.addTask {
                            let (text, fromNetwork) = await self.translateOne(item.text, pair: pair)
                            return (item.index, text, fromNetwork)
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
        }

        if wrote {
            trimIfNeeded()
            scheduleSave()
        }
        return result
    }

    private func langPair(_ direction: TranslateDirection) -> (source: String, target: String, myMemory: String) {
        switch direction {
        case .enToRu: return ("en", "ru", "en|ru")
        case .ruToEn: return ("ru", "en", "ru|en")
        case .enToZh: return ("en", "zh", "en|zh-CN")
        case .ruToZh: return ("ru", "zh", "ru|zh-CN")
        case .zhToRu: return ("zh", "ru", "zh-CN|ru")
        case .zhToEn: return ("zh", "en", "zh-CN|en")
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
        let providers: [() async -> String?] = [
            { await self.yandexOne(q, source: pair.source, target: pair.target) },
            { await self.googleGTX(q, source: pair.source, target: pair.target) },
            { await self.myMemory(q, langpair: pair.myMemory) },
            { await self.lingva(q, source: pair.source, target: pair.target) },
        ]

        for provider in providers {
            if Task.isCancelled { return ("", false) }
            guard let raw = await provider() else { continue }
            let useful = LangDetect.usefulTranslation(original: trimmed, translated: raw) ?? ""
            if useful.isEmpty { continue }
            cache[key] = useful
            dirty = true
            return (useful, true)
        }
        return ("", false)
    }

    // MARK: - Batch

    private func yandexBatch(_ texts: [String], source: String, target: String) async -> [String]? {
        guard !texts.isEmpty else { return [] }
        let ucid = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        guard var components = URLComponents(string: "https://translate.yandex.net/api/v1/tr.json/translate") else {
            return nil
        }
        components.queryItems = [
            URLQueryItem(name: "ucid", value: ucid),
            URLQueryItem(name: "srv", value: "android"),
            URLQueryItem(name: "format", value: "text"),
        ]
        guard let url = components.url else { return nil }

        var bodyItems = texts.map { URLQueryItem(name: "text", value: String($0.prefix(450))) }
        bodyItems.append(URLQueryItem(name: "lang", value: "\(source)-\(target)"))
        var bodyComponents = URLComponents()
        bodyComponents.queryItems = bodyItems

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = bodyComponents.percentEncodedQuery?.data(using: .utf8)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                return nil
            }
            let decoded = try JSONDecoder().decode(YandexResponse.self, from: data)
            guard decoded.code == 200 || decoded.code == nil else { return nil }
            guard let out = decoded.text, out.count == texts.count else { return nil }
            return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        } catch {
            return nil
        }
    }

    private func yandexOne(_ q: String, source: String, target: String) async -> String? {
        await yandexBatch([q], source: source, target: target)?.first
    }

    private func googleGTXBatch(_ texts: [String], source: String, target: String) async -> [String]? {
        guard !texts.isEmpty else { return [] }
        let joined = texts.map { String($0.prefix(450)) }.joined(separator: "\n")
        guard let raw = await googleGTX(joined, source: source, target: target) else { return nil }
        let parts = raw.components(separatedBy: "\n")
        if parts.count == texts.count {
            return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        if parts.count == texts.count + 1, parts.last?.isEmpty == true {
            return Array(parts.dropLast()).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        return nil
    }

    // MARK: - Disk cache

    private func ensureLoaded() async {
        guard !loaded else { return }
        loaded = true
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

    // MARK: - Single providers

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

private struct YandexResponse: Decodable {
    let code: Int?
    let text: [String]?
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0, !isEmpty else { return isEmpty ? [] : [self] }
        var chunks: [[Element]] = []
        var i = startIndex
        while i < endIndex {
            let j = index(i, offsetBy: size, limitedBy: endIndex) ?? endIndex
            chunks.append(Array(self[i..<j]))
            i = j
        }
        return chunks
    }
}
