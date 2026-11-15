import Combine
import Foundation
import OSLog
import UIKit

#if canImport(SpotifyiOS)
import SpotifyiOS
#endif

private let log = Logger(subsystem: "app.lyricnow.amir", category: "Spotify")

/// Talks to the Spotify app on this iPhone (App Remote).
@MainActor
final class SpotifyRemote: NSObject, ObservableObject {
    static let shared = SpotifyRemote()

    @Published private(set) var match: TrackMatch?
    @Published private(set) var artwork: UIImage?
    @Published private(set) var isPaused = true
    @Published private(set) var connected = false
    @Published private(set) var status = "Подключи Spotify"

    private let accessTokenKey = "lyricnow.spotify.token"
    private var artworkURI = ""

#if canImport(SpotifyiOS)
    private var _appRemote: SPTAppRemote?

    private var appRemote: SPTAppRemote {
        if let existing = _appRemote { return existing }
        let remote = makeAppRemote()
        _appRemote = remote
        return remote
    }

    private func makeAppRemote() -> SPTAppRemote {
        let configuration = SPTConfiguration(
            clientID: Config.spotifyClientID,
            redirectURL: Config.spotifyRedirectURI
        )
        configuration.playURI = ""
        let remote = SPTAppRemote(configuration: configuration, logLevel: .debug)
        remote.connectionParameters.accessToken = UserDefaults.standard.string(forKey: accessTokenKey)
        remote.delegate = self
        return remote
    }

    /// Call after the user pastes a new Client ID.
    func reloadConfiguration() {
        if let remote = _appRemote, remote.isConnected {
            remote.disconnect()
        }
        _appRemote = nil
        connected = false
        match = nil
        artwork = nil
        artworkURI = ""
        lastURI = ""
        authSessionID = nil
        isAuthorizing = false
        connectRetry = 0
        UserDefaults.standard.removeObject(forKey: accessTokenKey)
    }
#endif

    private var positionTimer: Timer?
    private var lastURI = ""
    private var authSessionID: UUID?
    private var isAuthorizing = false
    private var connectRetry = 0
    /// Don't tear down the socket right after coming back from Spotify auth.
    private var suppressDisconnectUntil: Date?

    func start() {
        OpenURLFix.installIfNeeded()
        guard Config.isSpotifyConfigured else {
            status = "Spotify"
            return
        }
#if canImport(SpotifyiOS)
        ensureTimer()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.connectOrAuthorize(forceAuth: false)
        }
#else
        status = "Нет SpotifyiOS SDK"
#endif
    }

    func stop() {
        positionTimer?.invalidate()
        positionTimer = nil
    }

    func forceConnect() {
#if canImport(SpotifyiOS)
        isAuthorizing = false
        connectRetry = 0
        connectOrAuthorize(forceAuth: true)
#endif
    }

    func handleOpenURL(_ url: URL) {
#if canImport(SpotifyiOS)
        isAuthorizing = false
        print("[LyricNow] callback URL: \(url.absoluteString)")

        let params = appRemote.authorizationParameters(from: url)
        print("[LyricNow] callback params: \(String(describing: params))")

        if let token = params?[SPTAppRemoteAccessTokenKey], !token.isEmpty {
            applyAuthToken(token)
        } else if let error = params?[SPTAppRemoteErrorDescriptionKey] {
            status = "Spotify"
            print("[LyricNow] auth error: \(error)")
        } else if let fragment = url.fragment, fragment.contains("access_token=") {
            let token = fragment
                .components(separatedBy: "&")
                .first(where: { $0.hasPrefix("access_token=") })?
                .replacingOccurrences(of: "access_token=", with: "")
            if let token, !token.isEmpty {
                applyAuthToken(token)
            }
        }
#endif
    }

    func reconnectIfNeeded() {
#if canImport(SpotifyiOS)
        guard !appRemote.isConnected else { return }
        // Returning from Spotify: prefer connecting with a saved token even if
        // authorizeAndPlayURI is still "in flight".
        let token = appRemote.connectionParameters.accessToken
            ?? UserDefaults.standard.string(forKey: accessTokenKey)
        if let token, !token.isEmpty {
            appRemote.connectionParameters.accessToken = token
            isAuthorizing = false
            connectRetry = 0
            scheduleConnect(after: 0.25)
            return
        }
        if isAuthorizing { return }
        connectOrAuthorize(forceAuth: false)
#endif
    }

    func disconnectForBackground() {
#if canImport(SpotifyiOS)
        if let until = suppressDisconnectUntil, Date() < until { return }
        guard !isAuthorizing else { return }
        if appRemote.isConnected {
            appRemote.disconnect()
            connected = false
        }
#endif
    }

    var playbackTime: TimeInterval {
        guard let match else { return 0 }
        if isPaused { return match.matchedAt }
        return match.matchedAt + Date().timeIntervalSince(match.matchedWallClock)
    }

    /// Jump Spotify playback to a lyric timestamp (seconds).
    func seek(to seconds: TimeInterval) {
#if canImport(SpotifyiOS)
        guard appRemote.isConnected else { return }
        let ms = max(0, Int((seconds * 1000).rounded()))
        // Optimistic local clock so karaoke jumps immediately.
        if let current = match {
            match = TrackMatch(
                title: current.title,
                artist: current.artist,
                album: current.album,
                matchedAt: TimeInterval(ms) / 1000.0,
                matchedWallClock: Date()
            )
        }
        appRemote.playerAPI?.seek(toPosition: ms) { [weak self] _, error in
            Task { @MainActor in
                if let error {
                    print("[LyricNow] seek error: \(error.localizedDescription)")
                }
                self?.refreshPlayerState()
            }
        }
#endif
    }

#if canImport(SpotifyiOS)
    private func ensureTimer() {
        guard positionTimer == nil else { return }
        positionTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPlayerState() }
        }
    }

    private func applyAuthToken(_ token: String) {
        appRemote.connectionParameters.accessToken = token
        UserDefaults.standard.set(token, forKey: accessTokenKey)
        // Plain connect() is reliable after auth; session-id connect often no-ops
        // until the next cold start (that's why reopen "fixed" it).
        authSessionID = nil
        connectRetry = 0
        suppressDisconnectUntil = Date().addingTimeInterval(8)
        status = "Spotify"
        scheduleConnect(after: 0.6)
        // Extra kicks — Spotify needs a beat after handing control back.
        scheduleConnect(after: 1.4)
        scheduleConnect(after: 2.5)
    }

    private func scheduleConnect(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            guard !self.appRemote.isConnected else { return }
            self.connectWithRetries()
        }
    }

    private func connectWithRetries() {
        let token = appRemote.connectionParameters.accessToken
            ?? UserDefaults.standard.string(forKey: accessTokenKey)
        guard let token, !token.isEmpty else {
            connectOrAuthorize(forceAuth: true)
            return
        }
        appRemote.connectionParameters.accessToken = token
        status = "Spotify"
        print("[LyricNow] connect attempt \(connectRetry + 1) (plain)")
        // Always plain connect when we already have an access token.
        appRemote.connect()
    }

    private func connectOrAuthorize(forceAuth: Bool) {
        if isAuthorizing, !forceAuth { return }

        if !forceAuth,
           let token = appRemote.connectionParameters.accessToken,
           !token.isEmpty {
            connectRetry = 0
            connectWithRetries()
            return
        }

        if forceAuth {
            appRemote.connectionParameters.accessToken = nil
            UserDefaults.standard.removeObject(forKey: accessTokenKey)
            authSessionID = nil
        }

        OpenURLFix.installIfNeeded()

        let sessionID = UUID()
        authSessionID = sessionID
        isAuthorizing = true
        connectRetry = 0
        status = "Открываю Spotify…"

        let opened = appRemote.authorizeAndPlayURI(
            "",
            asRadio: false,
            additionalScopes: nil,
            sessionIdentifier: sessionID
        )
        print("[LyricNow] authorizeAndPlayURI opened=\(opened)")

        if opened {
            status = "Разреши доступ в Spotify…"
        } else {
            // Should be rare after the openURL swizzle — still try once more.
            status = "Повторно открываю Spotify…"
            _ = appRemote.authorizeAndPlayURI("")
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, self.isAuthorizing else { return }
            self.isAuthorizing = false
            self.status = "Не вернулся токен — жми кнопку"
        }
    }

    private func refreshPlayerState() {
        guard appRemote.isConnected else { return }
        appRemote.playerAPI?.getPlayerState { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.status = error.localizedDescription
                    return
                }
                guard let state = result as? SPTAppRemotePlayerState else { return }
                self.apply(state: state)
            }
        }
    }

    private func apply(state: SPTAppRemotePlayerState) {
        connected = true
        isPaused = state.isPaused
        let track = state.track
        let title = track.name
        let artist = track.artist.name
        let album = track.album.name
        let positionSec = TimeInterval(state.playbackPosition) / 1000.0
        let uri = track.uri

        status = "\(artist) — \(title)"

        match = TrackMatch(
            title: title,
            artist: artist,
            album: album.isEmpty ? nil : album,
            matchedAt: positionSec,
            matchedWallClock: Date()
        )

        if uri != lastURI {
            lastURI = uri
            fetchArtwork(for: track)
        }
    }

    private func fetchArtwork(for track: SPTAppRemoteTrack) {
        let uri = track.uri
        guard artworkURI != uri else { return }
        artworkURI = uri
        // Slightly larger than screen so blur still looks rich.
        let size = CGSize(width: 720, height: 720)
        appRemote.imageAPI?.fetchImage(forItem: track, with: size, callback: { [weak self] (result: Any?, error: Error?) in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    print("[LyricNow] artwork error: \(error.localizedDescription)")
                    return
                }
                guard self.artworkURI == uri else { return }
                guard let image = result as? UIImage else {
                    print("[LyricNow] artwork: unexpected type \(String(describing: result))")
                    return
                }
                print("[LyricNow] artwork OK \(Int(image.size.width))x\(Int(image.size.height))")
                self.artwork = image
            }
        })
    }
#endif
}

#if canImport(SpotifyiOS)
extension SpotifyRemote: SPTAppRemoteDelegate {
    nonisolated func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        Task { @MainActor in
            self.isAuthorizing = false
            self.connectRetry = 0
            self.connected = true
            self.status = "Spotify подключён"
            print("[LyricNow] CONNECTED")
            appRemote.playerAPI?.delegate = self
            appRemote.playerAPI?.subscribe(toPlayerState: { _, _ in })
            self.refreshPlayerState()
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        Task { @MainActor in
            self.connected = false
            let message = error?.localizedDescription ?? "connect failed"
            print("[LyricNow] connect failed: \(message) retry=\(self.connectRetry)")

            let hasToken = self.appRemote.connectionParameters.accessToken != nil
                || UserDefaults.standard.string(forKey: self.accessTokenKey) != nil
            if hasToken, self.connectRetry < 6 {
                self.connectRetry += 1
                self.status = "Spotify"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    self?.connectWithRetries()
                }
                return
            }

            self.isAuthorizing = false
            self.status = "Spotify"
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        Task { @MainActor in
            self.connected = false
            if !self.isAuthorizing {
                self.status = "Отключён — жми кнопку"
            }
        }
    }
}

extension SpotifyRemote: SPTAppRemotePlayerStateDelegate {
    nonisolated func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        Task { @MainActor in
            self.apply(state: playerState)
        }
    }
}
#endif
