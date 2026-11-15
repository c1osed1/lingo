import Foundation

struct LyricsPayload {
    let lines: [LyricLine]
    let instrumental: Bool
    let synced: Bool
}

enum LyricsServiceError: LocalizedError {
    case notFound
    case badResponse
    case network

    var errorDescription: String? {
        switch self {
        case .notFound: return "Текст не найден"
        case .badResponse: return "lrclib не ответил"
        case .network: return "Нет сети"
        }
    }
}

actor LyricsService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.urlCache = URLCache(
            memoryCapacity: 8 * 1024 * 1024,
            diskCapacity: 32 * 1024 * 1024
        )
        return URLSession(configuration: config)
    }()

    private var memory: [String: LyricsPayload] = [:]

    func fetch(title: String, artist: String) async throws -> LyricsPayload {
        let key = "\(artist.lowercased())|\(title.lowercased())"
        if let cached = memory[key] { return cached }

        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: clean(title)),
            URLQueryItem(name: "artist_name", value: clean(artist)),
        ]

        if let exact = try? await load(url: components.url!) {
            memory[key] = exact
            return exact
        }

        // Fallback search
        var search = URLComponents(string: "https://lrclib.net/api/search")!
        search.queryItems = [
            URLQueryItem(name: "q", value: "\(clean(artist)) \(clean(title))"),
        ]
        let list: [LrcRecord] = try await getJSON(search.url!)
        guard let best = list
            .sorted(by: { score($0) > score($1) })
            .first
        else { throw LyricsServiceError.notFound }

        let payload = makePayload(best)
        memory[key] = payload
        return payload
    }

    private func load(url: URL) async throws -> LyricsPayload {
        let record: LrcRecord = try await getJSON(url)
        let payload = makePayload(record)
        if payload.instrumental || !payload.lines.isEmpty { return payload }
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
        request.setValue(
            "Lingo/1.0 (iOS; lyrics)",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw LyricsServiceError.badResponse
            }
            if http.statusCode == 404 { throw LyricsServiceError.notFound }
            guard (200..<300).contains(http.statusCode) else {
                throw LyricsServiceError.badResponse
            }
            return try JSONDecoder().decode(T.self, from: data)
        } catch let error as LyricsServiceError {
            throw error
        } catch is DecodingError {
            throw LyricsServiceError.badResponse
        } catch {
            throw LyricsServiceError.network
        }
    }

    private func clean(_ value: String) -> String {
        value
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct LrcRecord: Decodable {
    let trackName: String?
    let artistName: String?
    let instrumental: Bool?
    let plainLyrics: String?
    let syncedLyrics: String?
}
