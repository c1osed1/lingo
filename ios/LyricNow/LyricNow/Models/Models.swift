import Foundation

struct LyricLine: Identifiable, Equatable {
    var id: String { String(format: "%.3f|%@", time, text) }
    let time: TimeInterval
    let text: String
    var translation: String?
}

struct TrackMatch: Equatable {
    let title: String
    let artist: String
    let album: String?
    /// Spotify track URI — stable across Connect devices; better than title|artist for track changes.
    let uri: String
    /// Position in the song (seconds) at matchedWallClock.
    let matchedAt: TimeInterval
    let matchedWallClock: Date

    var identityKey: String {
        if !uri.isEmpty { return uri }
        return "\(artist)|\(title)"
    }
}

enum AppPhase: Equatable {
    case listening
    case loadingLyrics
    case translating
    case ready
    case empty(String)
    case error(String)
}

enum TranslateDirection: Equatable {
    case enToRu
    case ruToEn
    case enToZh
    case ruToZh
    case zhToRu
    case zhToEn
    case none
}
