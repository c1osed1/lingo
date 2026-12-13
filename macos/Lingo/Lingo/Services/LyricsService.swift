import Foundation

enum LyricsServiceError: LocalizedError {
    case notFound
    case badResponse
    case network

    var errorDescription: String? {
        switch self {
        case .notFound: return "Текст не найден"
        case .badResponse: return "Сервис текста не ответил"
        case .network: return "Нет сети"
        }
    }
}

/// Chain: lrclib → lrcmux (Deezer/KuGou/YTMusic) → lyrics.ovh.
actor LyricsService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 14
        config.httpAdditionalHeaders = [
            "User-Agent": "Lingo/1.1 (https://github.com/c1osed1/lingo)",
            "Accept": "application/json",
        ]
        return URLSession(configuration: config)
    }()

    private var memory: [String: LyricsPayload] = [:]

    private let lrclibBase = "https://lrclib.net"
    /// Aggregator fallback — LRCLIB-compatible surface over Deezer / KuGou / YT Music.
    private let lrcmuxBase = "https://api.lrcmux.dev/compat/lrclib"

    func fetch(title: String, artist: String) async throws -> LyricsPayload {
        let key = "\(artist.lowercased())|\(title.lowercased())"
        if let cached = memory[key] { return cached }

        let variants = queryVariants(title: title, artist: artist)

        for pair in variants {
            if let payload = try? await getExact(base: lrclibBase, title: pair.title, artist: pair.artist),
               usable(payload) {
                memory[key] = payload
                return payload
            }
        }

        if let payload = try? await searchBest(base: lrclibBase, title: title, artist: artist),
           usable(payload) {
            memory[key] = payload
            return payload
        }

        // Hard fallback — lrcmux aggregates providers when lrclib is empty / down.
        for pair in variants {
            if let payload = try? await getExact(base: lrcmuxBase, title: pair.title, artist: pair.artist),
               usable(payload) {
                memory[key] = payload
                print("[LingoMac] lyrics via lrcmux get")
                return payload
            }
        }

        if let payload = try? await searchBest(base: lrcmuxBase, title: title, artist: artist),
           usable(payload) {
            memory[key] = payload
            print("[LingoMac] lyrics via lrcmux search")
            return payload
        }

        if let payload = try? await lyricsOvh(title: title, artist: artist), usable(payload) {
            memory[key] = payload
            print("[LingoMac] lyrics via lyrics.ovh (plain)")
            return payload
        }

        throw LyricsServiceError.notFound
    }

    private func usable(_ payload: LyricsPayload) -> Bool {
        payload.instrumental || !payload.lines.isEmpty
    }

    private func getExact(base: String, title: String, artist: String) async throws -> LyricsPayload {
        var components = URLComponents(string: "\(base)/api/get")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]
        guard let url = components.url else { throw LyricsServiceError.badResponse }
        return try await load(url: url)
    }

    private func searchBest(base: String, title: String, artist: String) async throws -> LyricsPayload {
        var search = URLComponents(string: "\(base)/api/search")!
        search.queryItems = [
            URLQueryItem(name: "q", value: "\(artist) \(title)"),
        ]
        guard let url = search.url else { throw LyricsServiceError.badResponse }
        let list: [LrcRecord] = try await getJSON(url)
        guard let best = list.sorted(by: { score($0) > score($1) }).first else {
            throw LyricsServiceError.notFound
        }
        let payload = makePayload(best)
        if usable(payload) { return payload }
        throw LyricsServiceError.notFound
    }

    private func lyricsOvh(title: String, artist: String) async throws -> LyricsPayload {
        let a = artist.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? artist
        let t = title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? title
        guard let url = URL(string: "https://api.lyrics.ovh/v1/\(a)/\(t)") else {
            throw LyricsServiceError.badResponse
        }
        let decoded: LyricsOvhResponse = try await getJSON(url)
        let plain = decoded.lyrics?
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !plain.isEmpty else { throw LyricsServiceError.notFound }
        return LyricsPayload(lines: LyricsParser.plainToLines(plain), instrumental: false, synced: false)
    }

    private func load(url: URL) async throws -> LyricsPayload {
        let record: LrcRecord = try await getJSON(url)
        let payload = makePayload(record)
        if usable(payload) { return payload }
        throw LyricsServiceError.notFound
    }

    private func makePayload(_ record: LrcRecord) -> LyricsPayload {
        if record.instrumental == true {
            return LyricsPayload(lines: [], instrumental: true, synced: true)
        }
        if let synced = record.syncedLyrics, !synced.isEmpty {
            return LyricsPayload(lines: LyricsParser.parseLRC(synced), instrumental: false, synced: true)
        }
        if let plain = record.plainLyrics, !plain.isEmpty {
            return LyricsPayload(lines: LyricsParser.plainToLines(plain), instrumental: false, synced: false)
        }
        return LyricsPayload(lines: [], instrumental: false, synced: false)
    }

    private func score(_ record: LrcRecord) -> Int {
        var s = 0
        if record.syncedLyrics != nil { s += 100 }
        else if record.plainLyrics != nil { s += 40 }
        if record.instrumental == true { s -= 20 }
        return s
    }

    private func getJSON<T: Decodable>(_ url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.setValue("Lingo/1.1 (https://github.com/c1osed1/lingo)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw LyricsServiceError.badResponse }
            if http.statusCode == 404 { throw LyricsServiceError.notFound }
            guard (200..<300).contains(http.statusCode) else { throw LyricsServiceError.badResponse }
            return try JSONDecoder().decode(T.self, from: data)
        } catch let error as LyricsServiceError {
            throw error
        } catch is DecodingError {
            throw LyricsServiceError.badResponse
        } catch {
            throw LyricsServiceError.network
        }
    }

    private func queryVariants(title: String, artist: String) -> [(title: String, artist: String)] {
        let t0 = clean(title)
        let a0 = clean(artist)
        var out: [(String, String)] = [(t0, a0)]

        let t1 = stripDecorations(t0)
        let a1 = primaryArtist(a0)
        if t1 != t0 || a1 != a0 {
            out.append((t1, a1))
        }
        if t1 != t0 {
            out.append((t1, a0))
        }
        if a1 != a0 {
            out.append((t0, a1))
        }

        var seen = Set<String>()
        return out.filter { pair in
            let key = "\(pair.0.lowercased())|\(pair.1.lowercased())"
            return seen.insert(key).inserted
        }.map { (title: $0.0, artist: $0.1) }
    }

    private func clean(_ value: String) -> String {
        value
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func stripDecorations(_ title: String) -> String {
        var t = title
        let patterns = [
            #"\s*[\(\[][^\)\]]*(remaster|remix|live|edit|version|bonus|deluxe|feat\.?|ft\.?)[^\)\]]*[\)\]]"#,
            #"\s*-\s*(remaster(ed)?|remix|live|mono|stereo).*$"#,
        ]
        for pattern in patterns {
            t = t.replacingOccurrences(
                of: pattern,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        return clean(t)
    }

    private func primaryArtist(_ artist: String) -> String {
        let separators = [" feat.", " ft.", " featuring", " & ", " x ", ",", ";"]
        var cut = artist
        let lower = artist.lowercased()
        for sep in separators {
            if let range = lower.range(of: sep) {
                let idx = artist.index(artist.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: range.lowerBound))
                cut = String(artist[..<idx])
                break
            }
        }
        return clean(cut)
    }
}

private struct LrcRecord: Decodable {
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}

private struct LyricsOvhResponse: Decodable {
    let lyrics: String?
}
