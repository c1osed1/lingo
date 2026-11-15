import Combine
import Foundation

/// Spotify-only now playing. System Control Center is not readable for Spotify.
@MainActor
final class NowPlayingService: ObservableObject {
    let spotify = SpotifyRemote.shared

    @Published private(set) var match: TrackMatch?
    @Published private(set) var statusText = "Подключи Spotify"
    @Published private(set) var isPaused = true

    private var bag = Set<AnyCancellable>()

    func start() {
        bag.removeAll()

        spotify.$match
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.match = value }
            .store(in: &bag)

        spotify.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.statusText = value }
            .store(in: &bag)

        spotify.$isPaused
            .receive(on: RunLoop.main)
            .sink { [weak self] value in self?.isPaused = value }
            .store(in: &bag)

        spotify.start()
    }

    func stop() {
        // Keep SpotifyRemote.shared alive across view refreshes; only disconnect timer via lifecycle.
        bag.removeAll()
    }

    func handleOpenURL(_ url: URL) {
        spotify.handleOpenURL(url)
    }

    func reconnectIfNeeded() {
        spotify.reconnectIfNeeded()
    }

    var playbackTime: TimeInterval {
        spotify.playbackTime
    }
}
