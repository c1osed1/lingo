import SwiftUI

struct LyricsOverlayView: View {
    let lines: [LyricLine]
    let activeIndex: Int
    let phase: AppPhase
    let trackLabel: String
    let artwork: NSImage?

    var body: some View {
        ZStack {
            background
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var background: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if let artwork {
                    Image(nsImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .blur(radius: 28)
                        .scaleEffect(1.12)
                        .opacity(0.88)
                }
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.35),
                        Color.black.opacity(0.55),
                        Color.black.opacity(0.8),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .idle, .loading, .translating:
            VStack(spacing: 12) {
                ProgressView().controlSize(.regular)
                Text(statusTitle)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
        case .empty(let message), .error(let message):
            Text(message)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(40)
        case .ready:
            karaoke
        }
    }

    private var statusTitle: String {
        switch phase {
        case .idle: return trackLabel.isEmpty ? "Spotify" : trackLabel
        case .loading: return "Текст"
        case .translating: return "Перевод"
        default: return ""
        }
    }

    private var karaoke: some View {
        GeometryReader { geo in
            let mid = geo.size.height * 0.42
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        Color.clear.frame(height: mid)
                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            lineView(line, active: index == activeIndex)
                                .id(index)
                        }
                        Color.clear.frame(height: geo.size.height * 0.5)
                    }
                    .padding(.horizontal, 48)
                }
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
                .onChange(of: activeIndex) { _, newValue in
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
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.white.opacity(active ? 1 : 0.28))
                .shadow(color: .black.opacity(active ? 0.55 : 0.35), radius: active ? 10 : 4, y: 1)
                .fixedSize(horizontal: false, vertical: true)

            if let translation = line.translation, !translation.isEmpty {
                Text(translation)
                    .font(.system(size: 18, weight: .semibold))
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
