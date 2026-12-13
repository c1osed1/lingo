import SwiftUI

/// Fullscreen: only lyric + quiet translation.
struct LyricsScreen: View {
    @StateObject private var model = LyricsViewModel()
    @ObservedObject private var spotify = SpotifyRemote.shared
    @State private var showTranslationSettings = false

    var body: some View {
        ZStack {
            artworkBackground
            content

            VStack {
                HStack {
                    Spacer()
                    Button {
                        showTranslationSettings = true
                    } label: {
                        Image(systemName: "globe")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(12)
                            .background(Color.black.opacity(0.28))
                            .clipShape(Circle())
                    }
                    .padding(.trailing, 16)
                    .padding(.top, 10)
                }
                Spacer()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if model.phase == .listening || isErrorOrEmpty {
                model.forceConnect()
            }
        }
        .onLongPressGesture(minimumDuration: 1.2) {
            // Re-enter Client ID (minimal escape hatch).
            Config.clearClientID()
            SpotifyRemote.shared.reloadConfiguration()
            model.stop()
            NotificationCenter.default.post(name: .lingoNeedSetup, object: nil)
        }
        .sheet(isPresented: $showTranslationSettings) {
            TranslationSettingsSheet()
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
        .onOpenURL { model.handleOpenURL($0) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            model.onAppear()
        }
    }

    private var isErrorOrEmpty: Bool {
        switch model.phase {
        case .empty, .error: return true
        default: return false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .listening, .loadingLyrics, .translating:
            statusView
        case .empty(let message), .error(let message):
            Text(message)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(28)
        case .ready:
            karaoke
        }
    }

    private var artworkBackground: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                if let artwork = spotify.artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 22)
                        .scaleEffect(1.15)
                        .opacity(0.85)
                        .id(ObjectIdentifier(artwork))
                }

                LinearGradient(
                    colors: [
                        Color.black.opacity(0.35),
                        Color.black.opacity(0.55),
                        Color.black.opacity(0.78),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.55), value: ObjectIdentifier(spotify.artwork ?? UIImage()))
    }

    private var statusView: some View {
        VStack(spacing: 14) {
            ProgressView()
                .tint(.white.opacity(0.7))
            Text(statusTitle)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private var statusTitle: String {
        switch model.phase {
        case .listening:
            // Show real App Remote status — hardcoded "Spotify" hid connection failures.
            let s = spotify.status.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? "Подключаю…" : s
        case .loadingLyrics: return "Текст"
        case .translating: return "Перевод"
        default: return ""
        }
    }

    private var karaoke: some View {
        GeometryReader { geo in
            let mid = geo.size.height * 0.42
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 28) {
                        Color.clear.frame(height: mid)
                        ForEach(Array(model.lines.enumerated()), id: \.element.id) { index, line in
                            lineView(line, active: index == model.activeIndex)
                                .id(index)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    guard model.canSeek else { return }
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    model.seek(toLineAt: index)
                                }
                        }
                        Color.clear.frame(height: geo.size.height * 0.5)
                    }
                    .padding(.horizontal, 22)
                }
                // Only fade the lyrics into the cover — no overlay bands.
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black.opacity(0.35), location: 0.06),
                            .init(color: .black, location: 0.16),
                            .init(color: .black, location: 0.82),
                            .init(color: .black.opacity(0.35), location: 0.92),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .onChange(of: model.activeIndex) { _, newValue in
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(newValue, anchor: UnitPoint(x: 0.5, y: 0.42))
                    }
                }
            }
        }
    }

    private func lineView(_ line: LyricLine, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(line.text)
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(.white.opacity(active ? 1 : 0.28))
                .shadow(color: .black.opacity(active ? 0.55 : 0.35), radius: active ? 8 : 4, y: 1)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(active ? 0.42 : 0.18))
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .scaleEffect(active ? 1 : 0.97, anchor: .leading)
        .animation(.easeOut(duration: 0.28), value: active)
    }
}
