import AppKit
import Combine
import Foundation
import SwiftUI

@MainActor
final class LyricsController: ObservableObject {
    @Published private(set) var phase: AppPhase = .idle
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var activeIndex = 0
    @Published private(set) var trackLabel = ""
    @Published private(set) var artwork: NSImage?
    /// Pre-blurred cover wash for fullscreen — never live-blur in SwiftUI.
    @Published private(set) var blurredArtwork: NSImage?
    /// Always-on lock card — never dismissed while locked (only preview closes).
    @Published var lockScreenEnabled = true
    @Published private(set) var previewVisible = false
    /// Survives overlay refresh — `@State` would reset every tick.
    @Published var overlayExpanded = false

    let spotify = SpotifyController()
    let lockMonitor = LockScreenMonitor.shared

    private let lyricsService = LyricsService()
    private let translateService = TranslateService()
    private var bag = Set<AnyCancellable>()
    private var fetchTask: Task<Void, Never>?
    private var lastTrackKey = ""
    private var artworkURL: URL?
    private var artworkLoadingKey: String?
    private var artworkFailedKeys = Set<String>()
    private var tickTimer: Timer?
    private var morphing = false

    /// Overlay on screen → poll Spotify. Idle at desk → zero AppleScript / tick load.
    var isOverlayActive: Bool {
        previewVisible || (lockScreenEnabled && lockMonitor.isLocked)
    }

    func start() {
        // Show lock card immediately if already locked at launch.
        if lockScreenEnabled, lockMonitor.isLocked {
            presentLock()
        }
        syncActivity()

        spotify.$track
            .receive(on: RunLoop.main)
            .sink { [weak self] track in
                self?.handle(track: track)
            }
            .store(in: &bag)

        spotify.$needsAutomation
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshOverlay()
            }
            .store(in: &bag)

        spotify.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self, self.spotify.track == nil else { return }
                self.trackLabel = status
                self.refreshOverlay()
            }
            .store(in: &bag)

        lockMonitor.$isLocked
            .receive(on: RunLoop.main)
            .sink { [weak self] locked in
                self?.handleLock(locked)
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: .lingoForceHideOverlay)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.previewVisible = false
                self?.syncActivity()
            }
            .store(in: &bag)
    }

    func syncActivity() {
        guard !morphing else { return }
        let active = isOverlayActive
        // Fullscreen can use a slower poll — progress chrome is isolated.
        let interval: TimeInterval = overlayExpanded ? 0.7 : 0.45
        spotify.setPollingEnabled(active, interval: interval)
        if active {
            startTickTimer()
        } else {
            stopTickTimer()
        }
        syncDisplayWake()
    }

    /// Lock + Spotify playing → keep display awake so lyrics stay visible.
    private func syncDisplayWake() {
        let playing = spotify.track?.isPlaying == true
        let hold = lockScreenEnabled && lockMonitor.isLocked && playing
        DisplayWakeAssert.setEnabled(hold)
    }

    private func startTickTimer() {
        tickTimer?.invalidate()
        let interval: TimeInterval = overlayExpanded ? 0.45 : 0.3
        tickTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        if let tickTimer {
            RunLoop.main.add(tickTimer, forMode: .common)
        }
    }

    private func stopTickTimer() {
        tickTimer?.invalidate()
        tickTimer = nil
    }

    func togglePreview() {
        if previewVisible {
            hidePreview()
        } else {
            previewVisible = true
            presentPreview()
            syncActivity()
        }
    }

    func hidePreview() {
        previewVisible = false
        if overlayExpanded {
            overlayExpanded = false
            LockScreenWindowManager.shared.setOverlayExpanded(false)
        }
        LockScreenWindowManager.shared.hidePreview()
        syncActivity()
    }

    func toggleOverlayExpanded() {
        // Freeze Spotify/ticks during the morph — AppleScript on main was the expand hitch.
        morphing = true
        spotify.setPollingEnabled(false)
        stopTickTimer()

        overlayExpanded.toggle()
        LockScreenWindowManager.shared.setOverlayExpanded(overlayExpanded)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) { [weak self] in
            guard let self else { return }
            self.morphing = false
            self.syncActivity()
        }
    }

    func seek(to seconds: TimeInterval) {
        spotify.seek(to: seconds)
        guard !lines.isEmpty else { return }
        let idx = LyricsParser.activeIndex(in: lines, at: seconds)
        let next = idx >= 0 ? idx : 0
        if activeIndex != next { activeIndex = next }
    }

    private func handle(track: TrackMatch?) {
        guard let track else {
            trackLabel = spotify.status
            phase = .idle
            lines = []
            lastTrackKey = ""
            syncDisplayWake()
            refreshOverlay()
            return
        }

        trackLabel = "\(track.artist) — \(track.title)"
        let key = "\(track.artist)|\(track.title)"
        if key != lastTrackKey {
            lastTrackKey = key
            artwork = nil
            blurredArtwork = nil
            artworkURL = nil
            load(for: track)
            loadArtwork(for: track)
        } else if artwork == nil {
            loadArtwork(for: track)
        }
        syncDisplayWake()
        if !morphing { tick() }
    }

    private func tick() {
        guard !morphing, isOverlayActive, spotify.track != nil, !lines.isEmpty else { return }
        let idx = LyricsParser.activeIndex(in: lines, at: spotify.clock.position)
        let next = idx >= 0 ? idx : 0
        if activeIndex != next {
            activeIndex = next
        }
    }

    private func load(for track: TrackMatch) {
        fetchTask?.cancel()
        phase = .loading
        lines = []
        activeIndex = 0
        refreshOverlay()

        fetchTask = Task {
            do {
                let payload = try await lyricsService.fetch(title: track.title, artist: track.artist)
                if Task.isCancelled { return }

                if payload.instrumental {
                    phase = .empty("Instrumental")
                    refreshOverlay()
                    return
                }
                guard !payload.lines.isEmpty else {
                    phase = .empty("Текст не найден")
                    refreshOverlay()
                    return
                }

                var next = payload.lines
                let joined = next.map(\.text).joined(separator: "\n")
                let dir = LangDetect.direction(for: joined)

                // Show lyrics immediately — never block the card on "Перевод".
                lines = next
                phase = .ready
                refreshOverlay()

                if dir != .none, !LangDetect.alreadyInTarget(joined, direction: dir) {
                    _ = await translateService.translate(
                        lines: next.map(\.text),
                        direction: dir
                    ) { [weak self] index, translated in
                        guard let self else { return }
                        await MainActor.run {
                            guard self.lines.indices.contains(index) else { return }
                            let useful = LangDetect.usefulTranslation(
                                original: self.lines[index].text,
                                translated: translated
                            )
                            self.lines[index].translation = useful
                            self.refreshOverlay()
                        }
                    }
                }
            } catch {
                if Task.isCancelled { return }
                phase = .error(error.localizedDescription)
                refreshOverlay()
            }
        }
    }

    private func loadArtwork(for track: TrackMatch) {
        let key = "\(track.artist)|\(track.title)|\(track.spotifyTrackID ?? "")"
        if artwork != nil, artworkURL == track.artworkURL { return }
        if artworkLoadingKey == key { return }
        if artworkFailedKeys.contains(key) { return }

        artworkURL = track.artworkURL
        artworkLoadingKey = key
        let title = track.title
        let artist = track.artist
        let spotifyURL = track.artworkURL
        let trackID = track.spotifyTrackID

        Task {
            let image = await ArtworkLoader.load(
                spotifyURL: spotifyURL,
                spotifyTrackID: trackID,
                title: title,
                artist: artist
            )
            await MainActor.run {
                self.artworkLoadingKey = nil
                guard self.lastTrackKey == "\(artist)|\(title)" else { return }
                if let image {
                    self.artwork = image
                    self.artworkFailedKeys.remove(key)
                    print("[LingoMac] artwork OK \(Int(image.size.width))x\(Int(image.size.height))")
                    self.refreshOverlay()
                } else {
                    self.artworkFailedKeys.insert(key)
                    print("[LingoMac] artwork missing for \(artist) — \(title)")
                }
            }
            guard let image else { return }
            let blurred = await ArtworkLoader.blurredBackdrop(from: image)
            await MainActor.run {
                guard self.lastTrackKey == "\(artist)|\(title)" else { return }
                self.blurredArtwork = blurred
            }
        }
    }

    private func handleLock(_ locked: Bool) {
        guard lockScreenEnabled else {
            overlayExpanded = false
            LockScreenWindowManager.shared.hideLock()
            syncActivity()
            return
        }
        if locked {
            presentLock()
        } else {
            overlayExpanded = false
            LockScreenWindowManager.shared.setOverlayExpanded(false)
            LockScreenWindowManager.shared.hideLock()
        }
        syncActivity()
    }

    private func overlayRoot(isPreview: Bool) -> LyricsOverlayRoot {
        LyricsOverlayRoot(controller: self, isPreview: isPreview)
    }

    private func presentPreview() {
        // Mount once — SwiftUI observes @Published fields after that.
        LockScreenWindowManager.shared.showPreview(rootView: overlayRoot(isPreview: true))
    }

    private func presentLock() {
        LockScreenWindowManager.shared.showLock(rootView: overlayRoot(isPreview: false))
    }

    private func refreshOverlay() {
        // No NSHostingView.rootView churn. Ensure windows stay up when state flips.
        if previewVisible, LockScreenWindowManager.shared.previewIsVisible == false {
            presentPreview()
        }
        if lockMonitor.isLocked, lockScreenEnabled, LockScreenWindowManager.shared.lockIsVisible == false {
            presentLock()
        }
    }
}
