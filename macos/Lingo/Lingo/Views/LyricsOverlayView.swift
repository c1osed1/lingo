import SwiftUI

/// Compact lyrics card for lock screen / preview — sits under the clock, above the password field.
struct LyricsOverlayView: View {
    static let panelSize = CGSize(width: 560, height: 220)

    let lines: [LyricLine]
    let activeIndex: Int
    let phase: AppPhase
    let trackLabel: String
    let artwork: NSImage?
    var needsAutomation: Bool = false
    var isPreview: Bool = false
    var onClose: (() -> Void)? = nil
    var onGrantAutomation: (() -> Void)? = nil
    var onOpenSettings: (() -> Void)? = nil

    var body: some View {
        ZStack {
            if isPreview {
                Color.black.opacity(0.28)
                    .ignoresSafeArea()
                    .onTapGesture { onClose?() }
            }

            VStack(spacing: 14) {
                if isPreview {
                    previewChrome
                }
                panel
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var previewChrome: some View {
        HStack(spacing: 10) {
            Text("Esc · ⌘⇧L · клик вне карточки")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
            Button("Закрыть") { onClose?() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white.opacity(0.16), in: Capsule())
        }
    }

    private var panel: some View {
        ZStack {
            panelBackground
            panelContent
                .padding(.horizontal, 28)
                .padding(.vertical, 22)
        }
        .frame(width: Self.panelSize.width, height: Self.panelSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.45), radius: 28, y: 14)
    }

    private var panelBackground: some View {
        ZStack {
            if let artwork {
                Image(nsImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 26)
                    .scaleEffect(1.2)
                    .opacity(0.7)
            }
            LinearGradient(
                colors: [
                    Color.black.opacity(0.28),
                    Color.black.opacity(0.62),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .background(.ultraThinMaterial)
        }
    }

    @ViewBuilder
    private var panelContent: some View {
        if needsAutomation {
            automationBlocked
        } else {
            switch phase {
            case .idle, .loading, .translating:
                VStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text(statusTitle)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .empty(let message), .error(let message):
                Text(message)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                readyContent
            }
        }
    }

    private var automationBlocked: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Нужен доступ к Spotify")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            Text("Система должна разрешить Lingo → Automation → Spotify. Без этого трек не читается.")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("Разрешить") { onGrantAutomation?() }
                    .buttonStyle(.borderedProminent)
                Button("Настройки") { onOpenSettings?() }
                    .buttonStyle(.bordered)
                if isPreview {
                    Button("Закрыть") { onClose?() }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var readyContent: some View {
        let prev = neighbor(-1)
        let current = lines.indices.contains(activeIndex) ? lines[activeIndex] : nil
        let next = neighbor(1)

        return VStack(alignment: .leading, spacing: 10) {
            if !trackLabel.isEmpty {
                Text(trackLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.38))
                    .lineLimit(1)
            }

            if let prev {
                Text(prev.text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.22))
                    .lineLimit(1)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(current?.text ?? "")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 1)
                    .lineLimit(3)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)

                if let translation = current?.translation, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.48))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
            }
            .animation(.easeOut(duration: 0.28), value: activeIndex)

            if let next {
                Text(next.text)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white.opacity(0.22))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func neighbor(_ offset: Int) -> LyricLine? {
        let index = activeIndex + offset
        guard lines.indices.contains(index) else { return nil }
        return lines[index]
    }

    private var statusTitle: String {
        switch phase {
        case .idle: return trackLabel.isEmpty ? "Spotify" : trackLabel
        case .loading: return "Текст"
        case .translating: return "Перевод"
        default: return ""
        }
    }
}
