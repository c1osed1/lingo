import AppKit
import ApplicationServices
import Foundation

/// Position-only publisher — keeps progress smooth without invalidating the whole overlay tree.
@MainActor
final class SpotifyPlaybackClock: ObservableObject {
    @Published private(set) var position: TimeInterval = 0

    func set(_ value: TimeInterval, force: Bool = false) {
        if force || abs(position - value) >= 0.08 {
            position = value
        }
    }
}

/// Reads Spotify Desktop via AppleScript (Automation permission once).
@MainActor
final class SpotifyController: ObservableObject {
    @Published private(set) var track: TrackMatch?
    /// Nested — parent `objectWillChange` does NOT fire on position ticks (stops glass flicker).
    let clock = SpotifyPlaybackClock()
    @Published private(set) var status = "Spotify"
    @Published private(set) var lastError: String?
    @Published private(set) var needsAutomation = false

    private var timer: Timer?
    private let sep = "\u{1e}"
    private var prompting = false
    private var lastPublishedPosition: TimeInterval = -1
    private var pollingEnabled = false
    private var pollInFlight = false
    private var pollInterval: TimeInterval = 0.45
    /// AppleScript off the main thread — otherwise expand/scroll hitch every poll.
    private static let scriptQueue = DispatchQueue(label: "app.lingo.spotify.poll", qos: .utility)

    /// Idle (unlocked, no preview): no AppleScript. Active overlay: background poll.
    func setPollingEnabled(_ enabled: Bool, interval: TimeInterval = 0.45) {
        pollInterval = interval
        guard pollingEnabled != enabled else {
            if enabled {
                restartTimerIfNeeded()
            }
            return
        }
        pollingEnabled = enabled
        if enabled {
            startTimer()
            poll()
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    func start() {
        setPollingEnabled(true)
    }

    func stop() {
        setPollingEnabled(false)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func restartTimerIfNeeded() {
        guard pollingEnabled else { return }
        if timer == nil || abs((timer?.timeInterval ?? 0) - pollInterval) > 0.01 {
            startTimer()
        }
    }

    func requestAutomationAccess() {
        guard !prompting else { return }
        prompting = true
        Permissions.requestSpotifyAutomation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            self?.poll()
            self?.prompting = false
        }
    }

    /// One-shot read for menu / setup without enabling the hot loop.
    func pollOnce() {
        poll()
    }

    /// Seek Spotify to absolute seconds.
    func seek(to seconds: TimeInterval) {
        let clamped = max(0, seconds)
        clock.set(clamped, force: true)
        lastPublishedPosition = clamped
        if let current = track {
            track = TrackMatch(
                title: current.title,
                artist: current.artist,
                album: current.album,
                position: clamped,
                duration: current.duration,
                isPlaying: current.isPlaying,
                artworkURL: current.artworkURL,
                spotifyTrackID: current.spotifyTrackID
            )
        }

        let script = """
        tell application "Spotify"
          set player position to \(String(format: "%.3f", clamped))
        end tell
        """
        Self.scriptQueue.async {
            var error: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&error)
            DispatchQueue.main.async { [weak self] in
                if let error {
                    let code = error["NSAppleScriptErrorNumber"] as? Int
                    let message = (error["NSAppleScriptErrorMessage"] as? String) ?? "seek failed"
                    print("[LingoMac] seek error code=\(String(describing: code)) \(message)")
                    if code == -1743 {
                        self?.needsAutomation = true
                    }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    self?.poll()
                }
            }
        }
    }

    private func poll() {
        guard !pollInFlight else { return }

        guard isSpotifyRunning else {
            if track != nil { track = nil }
            clock.set(0, force: true)
            lastError = nil
            needsAutomation = false
            status = "Открой Spotify"
            return
        }

        let permission = Permissions.automationStatus(for: "com.spotify.client")
        if permission == .denied {
            if track != nil { track = nil }
            needsAutomation = true
            lastError = "Нет права Automation → Spotify"
            status = "Разреши Automation → Spotify"
            return
        }

        pollInFlight = true
        let sep = self.sep
        // IMPORTANT: avoid short AppleScript locals like `st` / `playing`.
        let script = """
        tell application "Spotify"
          set sep to ASCII character 30
          set stateName to (get player state) as string
          if stateName is "stopped" then
            return "stopped" & sep & "" & sep & "" & sep & "0" & sep & "0" & sep & "stopped" & sep & ""
          end if
          set trackName to name of current track
          set artistName to artist of current track
          set albumName to album of current track
          set posSec to player position
          set durSec to ((duration of current track) / 1000)
          set artURL to ""
          try
            set artURL to artwork url of current track
          end try
          set trackID to ""
          try
            set trackID to id of current track
          end try
          return trackName & sep & artistName & sep & albumName & sep & posSec & sep & durSec & sep & stateName & sep & artURL & sep & trackID
        end tell
        """

        Self.scriptQueue.async { [weak self] in
            var error: NSDictionary?
            let result = NSAppleScript(source: script)?.executeAndReturnError(&error).stringValue
            DispatchQueue.main.async {
                guard let self else { return }
                self.pollInFlight = false
                self.applyPoll(result: result, error: error, sep: sep)
            }
        }
    }

    private func applyPoll(result: String?, error: NSDictionary?, sep: String) {
        guard let result else {
            track = nil
            let code = error?["NSAppleScriptErrorNumber"] as? Int
            let message = (error?["NSAppleScriptErrorMessage"] as? String) ?? "AppleScript error"
            lastError = message
            if code == -1743 {
                needsAutomation = true
                status = "Разреши Automation → Spotify"
            } else {
                needsAutomation = false
                status = "Spotify: \(message)"
            }
            print("[LingoMac] AppleScript error code=\(String(describing: code)) \(message)")
            return
        }

        needsAutomation = false
        lastError = nil

        if result.hasPrefix("stopped") {
            if track != nil { track = nil }
            clock.set(0, force: true)
            status = "Spotify: stopped"
            return
        }

        let parts = result.components(separatedBy: sep)
        guard parts.count >= 7 else {
            status = "Bad Spotify payload"
            print("[LingoMac] bad payload parts=\(parts.count) raw=\(result.prefix(160))")
            return
        }

        let title = parts[0]
        let artist = parts[1]
        let album = parts[2]
        let pos = Self.parseNumber(parts[3])
        let duration = Self.parseNumber(parts[4])
        let stateName = parts[5].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isPlaying = stateName == "playing"
        let art = parts[6].trimmingCharacters(in: .whitespacesAndNewlines)
        let trackID = parts.count > 7
            ? parts[7].trimmingCharacters(in: .whitespacesAndNewlines)
            : ""

        let next = TrackMatch(
            title: title,
            artist: artist,
            album: album.isEmpty ? nil : album,
            position: pos,
            duration: duration,
            isPlaying: isPlaying,
            artworkURL: art.isEmpty ? nil : URL(string: art),
            spotifyTrackID: trackID.isEmpty ? nil : trackID
        )

        // Softer clock cadence — progress chrome only; keep main free for animations.
        let minDelta: TimeInterval = 0.2
        if abs(pos - lastPublishedPosition) >= minDelta || isPlaying != track?.isPlaying {
            clock.set(pos, force: true)
            lastPublishedPosition = pos
        }

        let identityChanged =
            track?.title != next.title
            || track?.artist != next.artist
            || track?.album != next.album
            || track?.duration != next.duration
            || track?.isPlaying != next.isPlaying
            || track?.artworkURL != next.artworkURL
            || track?.spotifyTrackID != next.spotifyTrackID

        if identityChanged || track == nil {
            track = next
        }

        let label = "\(artist) — \(title)"
        if status != label {
            status = label
        }
    }

    private static func parseNumber(_ raw: String) -> Double {
        Double(raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var isSpotifyRunning: Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
    }
}
