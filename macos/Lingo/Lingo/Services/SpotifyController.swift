import AppKit
import Foundation

/// Reads Spotify Desktop via AppleScript (Automation permission once).
@MainActor
final class SpotifyController: ObservableObject {
    @Published private(set) var track: TrackMatch?
    @Published private(set) var status = "Spotify"

    private var timer: Timer?

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard isSpotifyRunning else {
            track = nil
            status = "Открой Spotify"
            return
        }

        let script = """
        tell application "Spotify"
          if player state is stopped then return "stopped||||0|0|false|"
          set t to name of current track
          set a to artist of current track
          set al to album of current track
          set pos to player position
          set dur to ((duration of current track) / 1000)
          set playing to (player state is playing)
          set art to ""
          try
            set art to artwork url of current track
          end try
          return t & "|" & a & "|" & al & "|" & pos & "|" & dur & "|" & playing & "|" & art
        end tell
        """

        var error: NSDictionary?
        guard let result = NSAppleScript(source: script)?
            .executeAndReturnError(&error)
            .stringValue
        else {
            if let error {
                status = "Разреши Automation → Spotify"
                print("[LingoMac] AppleScript error: \(error)")
            }
            return
        }

        if result.hasPrefix("stopped") {
            track = nil
            status = "Spotify: stopped"
            return
        }

        let parts = result.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 7 else { return }

        let title = parts[0]
        let artist = parts[1]
        let album = parts[2]
        let position = Double(parts[3]) ?? 0
        let duration = Double(parts[4]) ?? 0
        let isPlaying = parts[5].lowercased() == "true"
        let art = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)
        let artURL = art.isEmpty ? nil : URL(string: art)

        track = TrackMatch(
            title: title,
            artist: artist,
            album: album.isEmpty ? nil : album,
            position: position,
            duration: duration,
            isPlaying: isPlaying,
            artworkURL: artURL
        )
        status = "\(artist) — \(title)"
    }

    private var isSpotifyRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
    }
}
