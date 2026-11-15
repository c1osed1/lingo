import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        Task { @MainActor in
            SpotifyRemote.shared.handleOpenURL(url)
        }
        return true
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        Task { @MainActor in
            guard Config.isSpotifyConfigured else { return }
            SpotifyRemote.shared.reconnectIfNeeded()
        }
    }

    func applicationWillResignActive(_ application: UIApplication) {
        Task { @MainActor in
            SpotifyRemote.shared.disconnectForBackground()
        }
    }
}

extension Notification.Name {
    static let lingoNeedSetup = Notification.Name("lingo.needSetup")
}

@main
struct LyricNowApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var configured = Config.isSpotifyConfigured

    var body: some Scene {
        WindowGroup {
            Group {
                if configured {
                    LyricsScreen()
                } else {
                    SetupScreen {
                        SpotifyRemote.shared.reloadConfiguration()
                        configured = true
                        // Kick auth as soon as setup finishes (don't wait for a remount quirk).
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                            SpotifyRemote.shared.start()
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
            .statusBarHidden(true)
            .onOpenURL { url in
                SpotifyRemote.shared.handleOpenURL(url)
            }
            .onReceive(NotificationCenter.default.publisher(for: .lingoNeedSetup)) { _ in
                configured = false
            }
        }
    }
}
