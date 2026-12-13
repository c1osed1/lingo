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
        installSpotifyWarmObserver()
        // One-shot: know current track + preload cover before first lock.
        spotify.pollOnce()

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
                self?.overlayExpanded = false
                self?.syncActivity()
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: .lingoCollapseOverlay)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.overlayExpanded = false
                if self.lockMonitor.isLocked, self.lockScreenEnabled, !self.previewVisible {
                    LockScreenWindowManager.shared.setOverlayExpanded(
                        false,
                        expandRoot: AnyView(
                            LyricsOverlayRoot(controller: self, isPreview: false, forcedExpanded: false)
                        ),
                        fromLock: true
                    )
                }
                self.syncActivity()
            }
            .store(in: &bag)

        NotificationCenter.default.publisher(for: .lingoTranslationSettingsChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.retranslateCurrentLines()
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
            ensureLyricsIfNeeded()
        } else {
            stopTickTimer()
        }
        syncDisplayWake()
    }

    /// Spotify posts this on track / play changes — warm cover without a hot poll loop.
    private func installSpotifyWarmObserver() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                // Idle: one AppleScript read + artwork cache. Overlay: normal poll already runs.
                guard let self, !self.isOverlayActive else { return }
                self.spotify.pollOnce()
            }
        }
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
        morphing = true
        spotify.setPollingEnabled(false)
        stopTickTimer()

        overlayExpanded.toggle()
        let fromLock = lockMonitor.isLocked && lockScreenEnabled && !previewVisible
        if fromLock {
            // Lock: in-place expand inside the same SkyLight window.
            LockScreenWindowManager.shared.setOverlayExpanded(
                overlayExpanded,
                expandRoot: AnyView(
                    LyricsOverlayRoot(
                        controller: self,
                        isPreview: false,
                        forcedExpanded: overlayExpanded
                    )
                ),
                fromLock: true
            )
        } else if overlayExpanded {
            LockScreenWindowManager.shared.setOverlayExpanded(
                true,
                expandRoot: AnyView(
                    LyricsOverlayRoot(controller: self, isPreview: true, forcedExpanded: true)
                ),
                fromLock: false
            )
        } else {
            LockScreenWindowManager.shared.setOverlayExpanded(false, fromLock: false)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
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
            applyCachedArtwork(for: track)
            // Lyrics only when card/lock is up — idle warm just preloads the cover.
            if isOverlayActive {
                load(for: track)
            } else {
                lines = []
                activeIndex = 0
                phase = .idle
                fetchTask?.cancel()
            }
            loadArtwork(for: track)
        } else {
            if artwork == nil {
                applyCachedArtwork(for: track)
                loadArtwork(for: track)
            }
            if isOverlayActive, lines.isEmpty, phase != .loading {
                load(for: track)
            }
        }
        syncDisplayWake()
        if !morphing { tick() }
    }

    private func applyCachedArtwork(for track: TrackMatch) {
        let artKey = ArtworkLoader.cacheKey(
            artist: track.artist,
            title: track.title,
            trackID: track.spotifyTrackID
        )
        if let hit = ArtworkLoader.cached(for: artKey) {
            artwork = hit.image
            blurredArtwork = hit.blurred
            artworkURL = track.artworkURL
        }
        // Keep previous cover on screen until the new one lands — no blank flash on lock.
    }

    private func ensureLyricsIfNeeded() {
        guard isOverlayActive, let track = spotify.track else { return }
        let key = "\(track.artist)|\(track.title)"
        guard key == lastTrackKey, lines.isEmpty, phase != .loading else { return }
        load(for: track)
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

                // Show lyrics immediately — never block the card on "Перевод".
                lines = next
                phase = .ready
                refreshOverlay()

                await applyTranslations(to: next)
            } catch {
                if Task.isCancelled { return }
                phase = .error(error.localizedDescription)
                refreshOverlay()
            }
        }
    }

    private func loadArtwork(for track: TrackMatch) {
        let key = ArtworkLoader.cacheKey(
            artist: track.artist,
            title: track.title,
            trackID: track.spotifyTrackID
        )
        if let hit = ArtworkLoader.cached(for: key) {
            artwork = hit.image
            if let blurred = hit.blurred { blurredArtwork = blurred }
            artworkURL = track.artworkURL
            if hit.blurred != nil { return }
            // Image cached but blur still missing — finish blur only.
        } else if artwork != nil, artworkURL == track.artworkURL {
            return
        }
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
            ArtworkLoader.store(image, blurred: blurred, for: key)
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
            // Unlock: drop lock UI hard — do not restore preview/expand leftovers.
            LockScreenWindowManager.shared.hideLock()
        }
        syncActivity()
    }

    private func presentPreview() {
        LockScreenWindowManager.shared.showPreview(
            rootView: LyricsOverlayRoot(controller: self, isPreview: true, forcedExpanded: false)
        )
    }

    private func presentLock() {
        LockScreenWindowManager.shared.showLock(
            rootView: LyricsOverlayRoot(controller: self, isPreview: false, forcedExpanded: false)
        )
    }

    private func refreshOverlay() {
        // Never resurrect the mini card while desktop Space fullscreen is up.
        if previewVisible,
           !overlayExpanded,
           !LockScreenWindowManager.shared.shouldKeepPreviewParked,
           LockScreenWindowManager.shared.previewIsVisible == false {
            presentPreview()
        }
        if lockMonitor.isLocked,
           lockScreenEnabled,
           LockScreenWindowManager.shared.lockIsVisible == false {
            presentLock()
        }
    }

    private func retranslateCurrentLines() {
        guard !lines.isEmpty else { return }
        let snapshot = lines.map { LyricLine(time: $0.time, text: $0.text, translation: nil) }
        lines = snapshot
        refreshOverlay()
        fetchTask?.cancel()
        fetchTask = Task {
            await applyTranslations(to: snapshot)
        }
    }

    private func applyTranslations(to sourceLines: [LyricLine]) async {
        let joined = sourceLines.map(\.text).joined(separator: "\n")
        let dir = LangDetect.direction(for: joined)
        guard dir != .none, !LangDetect.alreadyInTarget(joined, direction: dir) else { return }
        _ = await translateService.translate(
            lines: sourceLines.map(\.text),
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
}
