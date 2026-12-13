import SwiftUI

/// Stable SwiftUI root — observes the controller so AppKit never replaces `NSHostingView.rootView` on every tick.
struct LyricsOverlayRoot: View {
    @ObservedObject var controller: LyricsController
    let isPreview: Bool
    /// Compact and fullscreen use separate windows — pin expanded so the card host never morphs in-place.
    var forcedExpanded: Bool? = nil

    var body: some View {
        LyricsOverlayRootBody(
            controller: controller,
            spotify: controller.spotify,
            isPreview: isPreview,
            forcedExpanded: forcedExpanded
        )
    }
}

private struct LyricsOverlayRootBody: View {
    @ObservedObject var controller: LyricsController
    /// Track / automation only — position lives on `spotify.clock` and must NOT invalidate this body
    /// (full-tree redraw over NSVisualEffectView = lock-screen background flicker).
    @ObservedObject var spotify: SpotifyController
    let isPreview: Bool
    let forcedExpanded: Bool?

    var body: some View {
        let track = spotify.track
        LyricsOverlayView(
            lines: controller.lines,
            activeIndex: controller.activeIndex,
            phase: controller.phase,
            title: track?.title ?? "",
            artist: track?.artist ?? "",
            artwork: controller.artwork,
            blurredArtwork: controller.blurredArtwork,
            clock: spotify.clock,
            duration: track?.duration ?? 0,
            isPlaying: track?.isPlaying ?? false,
            needsAutomation: spotify.needsAutomation,
            isPreview: isPreview,
            expanded: forcedExpanded ?? controller.overlayExpanded,
            onToggleExpanded: { controller.toggleOverlayExpanded() },
            onSeek: { controller.seek(to: $0) },
            onGrantAutomation: { spotify.requestAutomationAccess() },
            onOpenSettings: { Permissions.openAutomationSettings() }
        )
    }
}
