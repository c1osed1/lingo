import AppKit
import ApplicationServices
import Foundation

/// Reads Spotify Desktop via AppleScript (Automation permission once).
@MainActor
final class SpotifyController: ObservableObject {
    @Published private(set) var track: TrackMatch?
    @Published private(set) var status = "Spotify"
    @Published private(set) var lastError: String?
    @Published private(set) var needsAutomation = false

    private var timer: Timer?
    private let sep = "\u{1e}"
    private var prompting = false

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Bring app forward and force the Automation TCC prompt for Spotify.
    func requestAutomationAccess() {
        guard !prompting else { return }
        prompting = true
        Permissions.requestSpotifyAutomation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            self?.poll()
            self?.prompting = false
        }
    }

    private func poll() {
        guard isSpotifyRunning else {
            track = nil
            lastError = nil
            needsAutomation = false
            status = "Открой Spotify"
            return
        }

        let permission = Permissions.automationStatus(for: "com.spotify.client")
        if permission == .denied {
            track = nil
            needsAutomation = true
            lastError = "Нет права Automation → Spotify"
            status = "Разреши Automation → Spotify"
            return
        }

        let script = """
        tell application "Spotify"
          if player state is stopped then return "stopped" & (ASCII character 30) & "" & (ASCII character 30) & "" & (ASCII character 30) & "0" & (ASCII character 30) & "0" & (ASCII character 30) & "false" & (ASCII character 30) & ""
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
          set s to ASCII character 30
          return t & s & a & s & al & s & pos & s & dur & s & playing & s & art
        end tell
        """

        var error: NSDictionary?
        guard let result = NSAppleScript(source: script)?
            .executeAndReturnError(&error)
            .stringValue
        else {
            needsAutomation = true
            track = nil
            let message = (error?["NSAppleScriptErrorMessage"] as? String)
                ?? "Разреши Automation → Spotify"
            lastError = message
            status = "Разреши Automation → Spotify"
            if let error { print("[LingoMac] AppleScript error: \(error)") }
            return
        }

        needsAutomation = false
        lastError = nil

        if result.hasPrefix("stopped") {
            track = nil
            status = "Spotify: stopped"
            return
        }

        let parts = result.components(separatedBy: sep)
        guard parts.count >= 7 else {
            status = "Bad Spotify payload"
            print("[LingoMac] bad payload parts=\(parts.count)")
            return
        }

        let title = parts[0]
        let artist = parts[1]
        let album = parts[2]
        let position = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let isPlaying = parts[5].lowercased().contains("true")
        let art = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)

        track = TrackMatch(
            title: title,
            artist: artist,
            album: album.isEmpty ? nil : album,
            position: position,
            duration: duration,
            isPlaying: isPlaying,
            artworkURL: art.isEmpty ? nil : URL(string: art)
        )
        status = "\(artist) — \(title)"
    }

    private var isSpotifyRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
    }
}
