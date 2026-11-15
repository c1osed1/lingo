import Combine
import Foundation

@MainActor
final class LyricsViewModel: ObservableObject {
    @Published private(set) var phase: AppPhase = .listening
    @Published private(set) var lines: [LyricLine] = []
    @Published private(set) var activeIndex = 0
    @Published private(set) var direction: TranslateDirection = .none
    @Published private(set) var trackLabel = ""
    @Published private(set) var canSeek = false

    let nowPlaying = NowPlayingService()

    private let lyricsService = LyricsService()
    private let translateService = TranslateService()
    private var tick: Timer?
    private var lastTrackKey = ""
    private var fetchTask: Task<Void, Never>?

    func start() {
        nowPlaying.start()
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.onTick() }
        }
    }

    func stop() {
        tick?.invalidate()
        tick = nil
        nowPlaying.stop()
        fetchTask?.cancel()
    }

    func handleOpenURL(_ url: URL) {
        nowPlaying.handleOpenURL(url)
    }

    func onAppear() {
        nowPlaying.reconnectIfNeeded()
    }

    /// Explicit user retry — always re-open Spotify auth.
    func forceConnect() {
        nowPlaying.spotify.forceConnect()
    }

    /// Tap a synced lyric → seek Spotify to that line.
    func seek(toLineAt index: Int) {
        guard canSeek, lines.indices.contains(index) else { return }
        let time = lines[index].time
        activeIndex = index
        nowPlaying.spotify.seek(to: time)
    }

    private func onTick() {
        if let match = nowPlaying.match {
            let key = match.identityKey
            if key != lastTrackKey {
                lastTrackKey = key
                trackLabel = "\(match.artist) — \(match.title)"
                print("[LyricNow] track → \(trackLabel) key=\(key)")
                load(for: match)
            }
            let time = nowPlaying.playbackTime
            let idx = LyricsParser.activeIndex(in: lines, at: time)
            activeIndex = idx >= 0 ? idx : 0
        } else if case .ready = phase {
            // keep last lyrics visible while reconnecting
        } else {
            phase = .listening
            trackLabel = nowPlaying.statusText
        }
    }

    private func load(for match: TrackMatch) {
        fetchTask?.cancel()
        phase = .loadingLyrics
        lines = []
        activeIndex = 0
        canSeek = false

        fetchTask = Task {
            do {
                let payload = try await lyricsService.fetch(
                    title: match.title,
                    artist: match.artist
                )
                if Task.isCancelled { return }

                if payload.instrumental {
                    phase = .empty("Instrumental")
                    return
                }
                guard !payload.lines.isEmpty else {
                    phase = .empty("Текст не найден")
                    return
                }

                var next = payload.lines
                let joined = next.map(\.text).joined(separator: "\n")
                let dir = LangDetect.direction(for: joined)
                direction = dir

                // Show lyrics immediately — never block on "Перевод".
                lines = next
                canSeek = payload.synced
                phase = .ready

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
                        }
                    }
                }
            } catch {
                if Task.isCancelled { return }
                phase = .error(error.localizedDescription)
            }
        }
    }
}
