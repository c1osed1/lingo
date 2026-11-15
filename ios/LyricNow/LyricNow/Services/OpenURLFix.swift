import UIKit

/// Spotify iOS SDK still calls deprecated `-[UIApplication openURL:]`,
/// which returns `false` on modern iOS even when Spotify is installed.
/// Swizzle it so authorizeAndPlayURI actually opens the real auth URL.
enum OpenURLFix {
    private static var didInstall = false

    static func installIfNeeded() {
        guard !didInstall else { return }
        didInstall = true

        let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.openURL(_:)))
        let replacement = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.lyricnow_openURL(_:)))
        guard let original, let replacement else { return }
        method_exchangeImplementations(original, replacement)
        print("[LyricNow] installed UIApplication.openURL: swizzle")
    }
}

private extension UIApplication {
    @objc func lyricnow_openURL(_ url: URL) -> Bool {
        print("[LyricNow] openURL swizzle → \(url.absoluteString)")
        open(url, options: [:], completionHandler: nil)
        return true
    }
}
