import Foundation

enum Config {
    private static let clientIDKey = "lingo.spotify.clientID"

    /// Redirect URI must be exactly this in Spotify Dashboard.
    static let spotifyRedirectURI = URL(string: "lyricnow://callback")!

    /// Bundle ID of the distributed app — put the same value in Spotify Dashboard.
    static let spotifyBundleIDHelp = Bundle.main.bundleIdentifier ?? "app.lingo.ios"

    /// Prefer value entered in the app; fall back to Secrets.xcconfig / Info.plist for Xcode builds.
    static var spotifyClientID: String {
        if let saved = UserDefaults.standard.string(forKey: clientIDKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !saved.isEmpty {
            return saved
        }
        let fromPlist = (Bundle.main.object(forInfoDictionaryKey: "SPOTIFY_CLIENT_ID") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !fromPlist.isEmpty, fromPlist != "YOUR_SPOTIFY_CLIENT_ID" {
            return fromPlist
        }
        return ""
    }

    static var isSpotifyConfigured: Bool {
        !spotifyClientID.isEmpty
    }

    static func saveClientID(_ raw: String) {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if id.isEmpty {
            UserDefaults.standard.removeObject(forKey: clientIDKey)
        } else {
            UserDefaults.standard.set(id, forKey: clientIDKey)
        }
    }

    static func clearClientID() {
        UserDefaults.standard.removeObject(forKey: clientIDKey)
    }
}
