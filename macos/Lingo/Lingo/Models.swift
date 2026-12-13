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
    let position: TimeInterval
    let duration: TimeInterval
    let isPlaying: Bool
    let artworkURL: URL?
    var spotifyTrackID: String? = nil
}

enum AppPhase: Equatable {
    case idle
    case loading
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

struct LyricsPayload {
    let lines: [LyricLine]
    let instrumental: Bool
    let synced: Bool
}
