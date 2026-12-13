import SwiftUI

/// Compact glass card (cover left / lyrics right) + optional fullscreen expand on cover tap.
struct LyricsOverlayView: View {
    static let panelSize = CGSize(width: 448, height: 168)
    /// Shared with AppKit glass frame — keep in lock with `LockScreenWindowManager`.
    static let lockDownshift: CGFloat = 28
    static var lockCardOffsetY: CGFloat { panelSize.height / 2 + lockDownshift }

    let lines: [LyricLine]
    let activeIndex: Int
    let phase: AppPhase
    let title: String
    let artist: String
    let artwork: NSImage?
    let blurredArtwork: NSImage?
    /// Not Observed here — only `OverlayProgressChrome` observes ticks (avoids glass flicker).
    let clock: SpotifyPlaybackClock
    let duration: TimeInterval
    let isPlaying: Bool
    var needsAutomation: Bool = false
    var isPreview: Bool = false
    var expanded: Bool = false
    var onToggleExpanded: (() -> Void)? = nil
    var onSeek: ((TimeInterval) -> Void)? = nil
    var onGrantAutomation: (() -> Void)? = nil
    var onOpenSettings: (() -> Void)? = nil

    @State private var scrubFraction: Double?
    /// Stays fat until late in the expand, then eases to square.
    @State private var clipRadius: CGFloat = 36
    /// Resolved once — recomputing wallpaper luminance every lyric tick flickered the glass.
    @State private var cachedAppearance: WidgetAppearance = .dark

    private let corner: CGFloat = 36
    private let artSize: CGFloat = 64
    private let expandCover: CGFloat = 280
    /// Short ease — springs + live blur were hitching on lock screen.
    private let expandAnim = Animation.easeInOut(duration: 0.34)

    private var appearance: WidgetAppearance { cachedAppearance }
    private var expandAppearance: WidgetAppearance { .dark }

    private var appearanceKey: String {
        let artKey = artwork.map { String(ObjectIdentifier($0).hashValue) } ?? "nil"
        return "\(title)|\(artist)|\(artKey)"
    }

    var body: some View {
        GeometryReader { geo in
            let card = Self.panelSize
            ZStack {
                // Compact and fullscreen live in separate NSWindows — no in-window morph.
                if expanded {
                    fullscreenPlayer
                } else {
                    compactCardBody
                }
            }
            .frame(
                width: expanded ? geo.size.width : (isPreview ? geo.size.width : card.width),
                height: expanded ? geo.size.height : (isPreview ? geo.size.height : card.height)
            )
            .clipShape(
                RoundedRectangle(cornerRadius: expanded ? 0 : clipRadius, style: .continuous)
            )
            // Preview window already has NSWindow shadow; lock card needs SwiftUI shadow.
            .shadow(
                color: (expanded || isPreview) ? .clear : appearance.cardShadow,
                radius: 22,
                y: 10
            )
            .offset(y: (!isPreview && !expanded) ? Self.lockCardOffsetY : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .onAppear {
            clipRadius = expanded ? 0 : corner
            cachedAppearance = resolveAppearance()
        }
        .onChange(of: appearanceKey) { _, _ in
            cachedAppearance = resolveAppearance()
        }
        .onChange(of: expanded) { _, isExpanded in
            clipRadius = isExpanded ? 0 : corner
        }
    }

    /// Lock screen glass sits on a dark shield — always white glyphs (never black-on-black).
    private func resolveAppearance() -> WidgetAppearance {
        if !isPreview { return .dark }
        return BackgroundAppearance.auto(artwork: artwork)
    }

    // MARK: - Compact

    private var compactCardBody: some View {
        let a = appearance
        return ZStack {
            RoundedRectangle(cornerRadius: clipRadius, style: .continuous)
                .fill(a.scrim.opacity(PanelGlassStyle.current == .frosted ? 0.34 : 0.28))
                .allowsHitTesting(false)

            Group {
                if needsAutomation {
                    automationBlocked(appearance: a)
                } else {
                    compactBody(appearance: a)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func compactBody(appearance a: WidgetAppearance) -> some View {
        HStack(alignment: .center, spacing: 16) {
            coverButton(size: artSize, corner: 12, appearance: a)

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(displayTitle)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(a.primary())
                            .lineLimit(1)
                        Text(displayArtist)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(a.primary(opacity: 0.55))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(a.primary(opacity: isPlaying ? 0.8 : 0.4))
                }

                OverlayProgressChrome(
                    clock: clock,
                    duration: duration,
                    appearance: a,
                    tall: false,
                    scrubFraction: $scrubFraction,
                    onSeek: onSeek
                )
                lyricsBlock(appearance: a, compact: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    // MARK: - Fullscreen

    private var fullscreenPlayer: some View {
        let a = expandAppearance
        return ZStack {
            FullscreenBackdrop(image: blurredArtwork ?? artwork)
                .equatable()

            HStack(alignment: .center, spacing: 48) {
                coverButton(size: expandCover, corner: 28, appearance: a)

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(displayTitle)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(a.primary())
                            .lineLimit(2)
                        Text(displayArtist)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(a.primary(opacity: 0.55))
                            .lineLimit(1)
                    }

                    OverlayProgressChrome(
                        clock: clock,
                        duration: duration,
                        appearance: a,
                        tall: true,
                        scrubFraction: $scrubFraction,
                        onSeek: onSeek
                    )

                    lyricsBlock(appearance: a, compact: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .frame(width: 520, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .leading)
            }
            .padding(.vertical, 52)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
    }

    // MARK: - Cover

    private func coverButton(size: CGFloat, corner: CGFloat, appearance a: WidgetAppearance) -> some View {
        Button {
            guard onToggleExpanded != nil else { return }
            withAnimation(expandAnim) {
                onToggleExpanded?()
            }
        } label: {
            Group {
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        a.artPlaceholder
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.28, weight: .light))
                            .foregroundStyle(a.primary(opacity: 0.45))
                    }
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(expanded ? "Свернуть" : "На весь экран")
        .allowsHitTesting(onToggleExpanded != nil)
    }

    // MARK: - Lyrics

    @ViewBuilder
    private func lyricsBlock(appearance a: WidgetAppearance, compact: Bool) -> some View {
        switch phase {
        case .idle, .loading, .translating:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(compact ? .mini : .regular)
                    .tint(a.primary(opacity: 0.55))
                Text(phase == .loading ? "Ищем текст…" : "Spotify…")
                    .font(.system(size: compact ? 13 : 16, weight: .semibold))
                    .foregroundStyle(a.primary(opacity: 0.4))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .empty(let message), .error(let message):
            Text(message)
                .font(.system(size: compact ? 16 : 22, weight: .bold))
                .foregroundStyle(a.primary(opacity: 0.55))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        case .ready:
            if compact {
                compactLyrics(appearance: a)
            } else {
                expandedLyrics(appearance: a)
            }
        }
    }

    private func compactLyrics(appearance a: WidgetAppearance) -> some View {
        let prev = neighbor(-1)
        let current = lines.indices.contains(activeIndex) ? lines[activeIndex] : nil
        let next = neighbor(1)

        return VStack(alignment: .leading, spacing: 3) {
            if let prev {
                Text(prev.text)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(a.primary(opacity: 0.32))
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture { onSeek?(prev.time) }
            }

            Text(current?.text ?? " ")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(a.primary())
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .contentShape(Rectangle())
                .onTapGesture {
                    if let current { onSeek?(current.time) }
                }

            if let translation = current?.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(a.primary(opacity: 0.42))
                    .lineLimit(1)
            }

            if let next {
                Text(next.text)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(a.primary(opacity: 0.32))
                    .lineLimit(1)
                    .contentShape(Rectangle())
                    .onTapGesture { onSeek?(next.time) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func expandedLyrics(appearance a: WidgetAppearance) -> some View {
        GeometryReader { geo in
            let mid = geo.size.height * 0.36
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        Color.clear.frame(height: mid)
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            appleLyricLine(line, active: index == activeIndex)
                                .id(index)
                                .contentShape(Rectangle())
                                .onTapGesture { onSeek?(line.time) }
                        }
                        Color.clear.frame(height: geo.size.height * 0.48)
                    }
                }
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.1),
                            .init(color: .black, location: 0.9),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: activeIndex) { _, newValue in
                    withAnimation(.easeOut(duration: 0.22)) {
                        proxy.scrollTo(newValue, anchor: UnitPoint(x: 0.5, y: 0.36))
                    }
                }
                .onAppear {
                    proxy.scrollTo(activeIndex, anchor: UnitPoint(x: 0.5, y: 0.36))
                }
            }
        }
    }

    private func appleLyricLine(_ line: LyricLine, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(line.text)
                .font(.system(size: 32, weight: .bold))
                .foregroundStyle(Color.white.opacity(active ? 1 : 0.28))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Color.white.opacity(active ? 0.40 : 0.16))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // No per-line .animation — was stacking with scrollTo and hitching.
    }

    private func automationBlocked(appearance a: WidgetAppearance) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spotify access needed")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(a.primary())
            Text("Allow Automation for Spotify so Lingo can read the track.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(a.primary(opacity: 0.55))
            HStack(spacing: 8) {
                Button("Allow") { onGrantAutomation?() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                Button("Settings") { onOpenSettings?() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
    }

    private var displayTitle: String { title.isEmpty ? "Lingo" : title }
    private var displayArtist: String { artist.isEmpty ? "Spotify" : artist }

    private func neighbor(_ offset: Int) -> LyricLine? {
        let index = activeIndex + offset
        guard lines.indices.contains(index) else { return nil }
        return lines[index]
    }
}

/// Pre-rasterized cover wash — skips body when artwork identity unchanged (lyric ticks won't redraw it).
private struct FullscreenBackdrop: View, Equatable {
    let image: NSImage?

    static func == (lhs: FullscreenBackdrop, rhs: FullscreenBackdrop) -> Bool {
        switch (lhs.image, rhs.image) {
        case (nil, nil): return true
        case let (a?, b?): return ObjectIdentifier(a) == ObjectIdentifier(b)
        default: return false
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .opacity(0.9)
                }
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.28),
                        Color.black.opacity(0.5),
                        Color.black.opacity(0.78),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
        .transaction { $0.animation = nil }
    }
}

/// Isolates position ticks so the glass card / lyrics tree is not redrawn every poll.
private struct OverlayProgressChrome: View {
    @ObservedObject var clock: SpotifyPlaybackClock
    let duration: TimeInterval
    let appearance: WidgetAppearance
    let tall: Bool
    @Binding var scrubFraction: Double?
    var onSeek: ((TimeInterval) -> Void)?

    private var shown: TimeInterval {
        if let scrubFraction, duration > 0 { return scrubFraction * duration }
        return clock.position
    }

    var body: some View {
        VStack(spacing: tall ? 6 : 3) {
            progressBar(hitHeight: tall ? 18 : 14)
            HStack {
                Text(formatTime(shown))
                    .font(.system(size: tall ? 11 : 9, weight: .medium).monospacedDigit())
                    .foregroundStyle(appearance.primary(opacity: 0.45))
                Spacer()
                Text(duration > 0 ? "−\(formatTime(max(0, duration - shown)))" : "−0:00")
                    .font(.system(size: tall ? 11 : 9, weight: .medium).monospacedDigit())
                    .foregroundStyle(appearance.primary(opacity: 0.45))
            }
        }
    }

    private func progressBar(hitHeight: CGFloat) -> some View {
        GeometryReader { geo in
            let progress: CGFloat = {
                if let scrubFraction { return CGFloat(min(max(scrubFraction, 0), 1)) }
                guard duration > 0 else { return 0 }
                return CGFloat(min(max(clock.position / duration, 0), 1))
            }()

            ZStack(alignment: .leading) {
                Capsule().fill(appearance.progressTrack)
                    .frame(height: 3)
                Capsule()
                    .fill(appearance.progressFill)
                    .frame(width: max(4, geo.size.width * progress), height: 3)
                Circle()
                    .fill(appearance.progressFill)
                    .frame(width: scrubFraction == nil ? 0 : 8, height: scrubFraction == nil ? 0 : 8)
                    .offset(x: max(0, geo.size.width * progress - 4))
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard duration > 0, onSeek != nil else { return }
                        scrubFraction = Double(min(max(value.location.x / max(geo.size.width, 1), 0), 1))
                    }
                    .onEnded { value in
                        guard duration > 0, let onSeek else {
                            scrubFraction = nil
                            return
                        }
                        let fraction = Double(min(max(value.location.x / max(geo.size.width, 1), 0), 1))
                        scrubFraction = nil
                        onSeek(fraction * duration)
                    }
            )
        }
        .frame(height: hitHeight)
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let total = max(0, Int(t.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
