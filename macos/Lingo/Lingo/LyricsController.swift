import AppKit
import Combine
import Foundation

@MainActor
final class LyricsController: ObservableObject {
    @Published private(set) var phase: AppPhase = .idle
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var activeIndex = 0
    @Published private(set) var trackLabel = ""
    @Published private(set) var artwork: NSImage?
    @Published var lockScreenEnabled = true
    @Published private(set) var previewVisible = false

    let spotify = SpotifyController()
    let lockMonitor = LockScreenMonitor.shared

    private let lyricsService = LyricsService()
    private let translateService = TranslateService()
    private var bag = Set<AnyCancellable>()
    private var fetchTask: Task<Void, Never>?
    private var lastTrackKey = ""
    private var artworkURL: URL?

    func start() {
        spotify.start()

        spotify.$track
            .receive(on: RunLoop.main)
            .sink { [weak self] track in
                self?.handle(track: track)
            }
            .store(in: &bag)

        lockMonitor.$isLocked
            .receive(on: RunLoop.main)
            .sink { [weak self] locked in
                self?.handleLock(locked)
            }
            .store(in: &bag)

        Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func togglePreview() {
        if previewVisible {
            previewVisible = false
            if !lockMonitor.isLocked {
                LockScreenWindowManager.shared.hide()
            }
        } else {
            previewVisible = true
            presentOverlay(preview: true)
        }
    }

    private func handle(track: TrackMatch?) {
        guard let track else {
            trackLabel = spotify.status
            phase = .idle
            lines = []
            lastTrackKey = ""
            refreshOverlay()
            return
        }

        trackLabel = "\(track.artist) — \(track.title)"
        let key = "\(track.artist)|\(track.title)"
        if key != lastTrackKey {
            lastTrackKey = key
            load(for: track)
        }
        loadArtwork(track.artworkURL)
        tick()
    }

    private func tick() {
        guard let track = spotify.track, !lines.isEmpty else { return }
        let idx = LyricsParser.activeIndex(in: lines, at: track.position)
        activeIndex = idx >= 0 ? idx : 0
        refreshOverlay()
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

                if dir != .none, !LangDetect.alreadyInTarget(joined, direction: dir) {
                    phase = .translating
                    refreshOverlay()
                    let translations = await translateService.translate(
                        lines: next.map(\.text),
                        direction: dir
                    )
                    if Task.isCancelled { return }
                    for i in next.indices {
                        next[i].translation = LangDetect.usefulTranslation(
                            original: next[i].text,
                            translated: translations.indices.contains(i) ? translations[i] : ""
                        )
                    }
                }

                lines = next
                phase = .ready
                refreshOverlay()
            } catch {
                if Task.isCancelled { return }
                phase = .error(error.localizedDescription)
                refreshOverlay()
            }
        }
    }

    private func loadArtwork(_ url: URL?) {
        guard let url, url != artworkURL else { return }
        artworkURL = url
        Task {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let image = NSImage(data: data) {
                    await MainActor.run { self.artwork = image }
                }
            } catch {
                // keep previous art
            }
        }
    }

    private func handleLock(_ locked: Bool) {
        guard lockScreenEnabled else {
            if !previewVisible { LockScreenWindowManager.shared.hide() }
            return
        }
        if locked {
            presentOverlay(preview: false)
        } else if !previewVisible {
            LockScreenWindowManager.shared.hide()
        }
    }

    private func presentOverlay(preview: Bool) {
        let view = LyricsOverlayView(
            lines: lines,
            activeIndex: activeIndex,
            phase: phase,
            trackLabel: trackLabel,
            artwork: artwork
        )
        LockScreenWindowManager.shared.show(rootView: view, preview: preview)
    }

    private func refreshOverlay() {
        guard lockMonitor.isLocked || previewVisible else { return }
        let view = LyricsOverlayView(
            lines: lines,
            activeIndex: activeIndex,
            phase: phase,
            trackLabel: trackLabel,
            artwork: artwork
        )
        LockScreenWindowManager.shared.update(rootView: view)
        if previewVisible || lockMonitor.isLocked {
            LockScreenWindowManager.shared.show(rootView: view, preview: previewVisible && !lockMonitor.isLocked)
        }
    }
}
