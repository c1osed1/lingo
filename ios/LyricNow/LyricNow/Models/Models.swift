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
    /// Position in the song (seconds) at matchedWallClock.
    let matchedAt: TimeInterval
    let matchedWallClock: Date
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
    case none
}
