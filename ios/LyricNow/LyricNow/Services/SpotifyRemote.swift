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
        transportFailCount = 0
        UserDefaults.standard.removeObject(forKey: accessTokenKey)
    }
#endif

    private var positionTimer: Timer?
    private var lastURI = ""
    private var authSessionID: UUID?
    private var isAuthorizing = false
    private var connectRetry = 0
    /// Connection refused to localhost:9095 — Spotify App Remote bridge isn't up yet.
    private var transportFailCount = 0
    private var lastWakeAt: Date?
    /// Don't tear down the socket right after coming back from Spotify auth.
    private var suppressDisconnectUntil: Date?
    /// Connect track skips often drop App Remote — auto-reconnect a few times.
    private var disconnectReconnects = 0

    func start() {
        OpenURLFix.installIfNeeded()
        guard Config.isSpotifyConfigured else {
            status = "Нужен Client ID"
            return
        }
#if canImport(SpotifyiOS)
        ensureTimer()
        status = "Подключаю…"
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

    /// Tap-to-retry: wake Spotify transport first; only wipe token if none works.
    func forceConnect() {
#if canImport(SpotifyiOS)
        isAuthorizing = false
        connectRetry = 0
        transportFailCount = 0
        if hasAccessToken {
            wakeSpotifyTransport(forceReauth: false)
        } else {
            connectOrAuthorize(forceAuth: true)
        }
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
            status = "Ошибка Spotify — тапни"
            print("[LyricNow] auth error: \(error)")
        } else if let fragment = url.fragment, fragment.contains("access_token=") {
            let token = fragment
                .components(separatedBy: "&")
                .first(where: { $0.hasPrefix("access_token=") })?
                .replacingOccurrences(of: "access_token=", with: "")
            if let token, !token.isEmpty {
                applyAuthToken(token)
            }
        } else if hasAccessToken {
            // Returned from a wake hop without a new token — just connect.
            isAuthorizing = false
            transportFailCount = 0
            connectRetry = 0
            scheduleConnect(after: 0.35)
            scheduleConnect(after: 1.2)
        }
#endif
    }

    func reconnectIfNeeded() {
#if canImport(SpotifyiOS)
        guard !appRemote.isConnected else { return }
        // Returning from Spotify: prefer connecting with a saved token even if
        // authorizeAndPlayURI is still "in flight".
        if let token = storedAccessToken {
            appRemote.connectionParameters.accessToken = token
            isAuthorizing = false
            connectRetry = 0
            transportFailCount = 0
            status = "Подключаю…"
            scheduleConnect(after: 0.25)
            scheduleConnect(after: 1.0)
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
                uri: current.uri,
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
        // Slightly faster poll — Connect (play on Mac) often skips playerStateDidChange.
        let timer = Timer(timeInterval: 0.35, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshPlayerState() }
        }
        RunLoop.main.add(timer, forMode: .common)
        positionTimer = timer
    }

    private var hasAccessToken: Bool { storedAccessToken != nil }

    private var storedAccessToken: String? {
        let token = appRemote.connectionParameters.accessToken
            ?? UserDefaults.standard.string(forKey: accessTokenKey)
        guard let token, !token.isEmpty else { return nil }
        return token
    }

    private func applyAuthToken(_ token: String) {
        appRemote.connectionParameters.accessToken = token
        UserDefaults.standard.set(token, forKey: accessTokenKey)
        // Plain connect() is reliable after auth; session-id connect often no-ops
        // until the next cold start (that's why reopen "fixed" it).
        authSessionID = nil
        isAuthorizing = false
        connectRetry = 0
        transportFailCount = 0
        suppressDisconnectUntil = Date().addingTimeInterval(8)
        status = "Подключаю…"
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
        guard let token = storedAccessToken else {
            connectOrAuthorize(forceAuth: true)
            return
        }
        appRemote.connectionParameters.accessToken = token
        status = "Подключаю…"
        print("[LyricNow] connect attempt \(connectRetry + 1) (plain)")
        // Always plain connect when we already have an access token.
        appRemote.connect()
    }

    /// Spotify App Remote listens only while Spotify is awake — open it without wiping the token.
    private func wakeSpotifyTransport(forceReauth: Bool) {
        if let lastWakeAt, Date().timeIntervalSince(lastWakeAt) < 4 { return }
        lastWakeAt = Date()
        OpenURLFix.installIfNeeded()
        suppressDisconnectUntil = Date().addingTimeInterval(12)
        connectRetry = 0

        if forceReauth {
            appRemote.connectionParameters.accessToken = nil
            UserDefaults.standard.removeObject(forKey: accessTokenKey)
            authSessionID = nil
        }

        let sessionID = UUID()
        authSessionID = sessionID
        isAuthorizing = true
        status = "Открываю Spotify…"
        print("[LyricNow] wakeSpotifyTransport forceReauth=\(forceReauth)")

        let opened = appRemote.authorizeAndPlayURI(
            "",
            asRadio: false,
            additionalScopes: nil,
            sessionIdentifier: sessionID
        )
        if !opened {
            _ = appRemote.authorizeAndPlayURI("")
        }

        // Also try a plain open — helps when authorize returns false but Spotify is installed.
        if let spotifyURL = URL(string: "spotify://") {
            UIApplication.shared.open(spotifyURL, options: [:], completionHandler: nil)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 18) { [weak self] in
            guard let self, self.isAuthorizing else { return }
            self.isAuthorizing = false
            self.status = "Тапни, чтобы подключить"
        }
    }

    private func connectOrAuthorize(forceAuth: Bool) {
        if isAuthorizing, !forceAuth { return }

        if !forceAuth, hasAccessToken {
            connectRetry = 0
            connectWithRetries()
            return
        }

        wakeSpotifyTransport(forceReauth: forceAuth)
    }

    private func isTransportDown(_ error: Error?) -> Bool {
        guard let error else { return false }
        let ns = error as NSError
        if ns.domain == "com.spotify.app-remote.transport" { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain,
           underlying.code == 61 {
            return true
        }
        let text = error.localizedDescription.lowercased()
        return text.contains("connection refused")
            || text.contains("stream error")
            || text.contains("connection attempt failed")
    }

    private func refreshPlayerState() {
        guard appRemote.isConnected else { return }
        appRemote.playerAPI?.getPlayerState { [weak self] result, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    // Transient Connect blips — don't clobber UI; reconnect quietly.
                    print("[LyricNow] getPlayerState: \(error.localizedDescription)")
                    if self.isTransportDown(error) || error.localizedDescription.lowercased().contains("end of stream") {
                        self.scheduleReconnectAfterDrop()
                    }
                    return
                }
                guard let state = result as? SPTAppRemotePlayerState else { return }
                self.apply(state: state)
            }
        }
    }

    private func apply(state: SPTAppRemotePlayerState) {
        connected = true
        disconnectReconnects = 0
        isPaused = state.isPaused
        let track = state.track
        let title = track.name
        let artist = track.artist.name
        let album = track.album.name
        let positionSec = TimeInterval(state.playbackPosition) / 1000.0
        let uri = track.uri

        let previous = match
        let uriChanged = !uri.isEmpty && uri != lastURI
        // Connect sometimes keeps a stale name for a beat but resets position on skip.
        let positionReset = (previous?.matchedAt ?? 0) > 20 && positionSec < 4
        let nameChanged = previous.map { $0.title != title || $0.artist != artist } ?? true

        if uriChanged || (positionReset && nameChanged) {
            print("[LyricNow] track change uri=\(uri) title=\(title)")
            lastURI = uri
            fetchArtwork(for: track)
        } else if uriChanged == false, uri.isEmpty, nameChanged {
            // URI missing on some Connect payloads — still treat name change as a new track.
            print("[LyricNow] track change (name) title=\(title)")
            fetchArtwork(for: track)
        }

        status = "\(artist) — \(title)"

        match = TrackMatch(
            title: title,
            artist: artist,
            album: album.isEmpty ? nil : album,
            uri: uri,
            matchedAt: positionSec,
            matchedWallClock: Date()
        )
    }

    private func scheduleReconnectAfterDrop() {
        guard !isAuthorizing, hasAccessToken else { return }
        guard disconnectReconnects < 5 else {
            status = "Тапни, чтобы подключить"
            return
        }
        disconnectReconnects += 1
        connected = false
        connectRetry = 0
        transportFailCount = 0
        status = "Переподключаю…"
        print("[LyricNow] reconnect after drop #\(disconnectReconnects)")
        scheduleConnect(after: 0.4)
        scheduleConnect(after: 1.2)
        scheduleConnect(after: 2.4)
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
            self.transportFailCount = 0
            self.connected = true
            self.disconnectReconnects = 0
            self.status = "Spotify подключён"
            print("[LyricNow] CONNECTED")
            appRemote.playerAPI?.delegate = self
            // Re-subscribe every connect — Connect track skips can kill the previous subscription.
            appRemote.playerAPI?.subscribe(toPlayerState: { result, error in
                if let error {
                    print("[LyricNow] subscribe error: \(error.localizedDescription)")
                } else {
                    print("[LyricNow] playerState subscribed \(String(describing: result))")
                }
            })
            self.refreshPlayerState()
            // Extra poll shortly after connect — first Connect state is often one track behind.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.refreshPlayerState()
            }
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        Task { @MainActor in
            self.connected = false
            let message = error?.localizedDescription ?? "connect failed"
            print("[LyricNow] connect failed: \(message) retry=\(self.connectRetry) transportFails=\(self.transportFailCount)")

            let transportDown = self.isTransportDown(error)
            if transportDown {
                self.transportFailCount += 1
            }

            // Token exists but Spotify isn't listening on :9095 → wake the app, don't spin forever.
            if self.hasAccessToken {
                if transportDown, self.transportFailCount >= 2 {
                    self.wakeSpotifyTransport(forceReauth: false)
                    return
                }
                if self.connectRetry < 4 {
                    self.connectRetry += 1
                    self.status = "Подключаю…"
                    let delay: TimeInterval = transportDown ? 1.4 : 0.7
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                        self?.connectWithRetries()
                    }
                    return
                }
                self.status = "Тапни, чтобы подключить"
                return
            }

            self.isAuthorizing = false
            self.status = "Тапни, чтобы подключить"
        }
    }

    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        Task { @MainActor in
            self.connected = false
            let message = error?.localizedDescription ?? "disconnected"
            print("[LyricNow] disconnected: \(message)")
            if self.isAuthorizing { return }
            // Playing on Mac via Connect often ends the stream on track change — reconnect immediately.
            self.scheduleReconnectAfterDrop()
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
