import AppKit
import SwiftUI

@MainActor
final class SetupWindowController: NSObject {
    static let shared = SetupWindowController()

    private var window: NSWindow?
    private let model = SetupViewModel()

    func show() {
        model.refresh()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let window {
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
            return
        }

        let root = SetupView(model: model)
        let hosting = NSHostingController(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Настройка Lingo"
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 420, height: 500))
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }
}

@MainActor
final class SetupViewModel: ObservableObject {
    @Published var spotifyOK = false
    @Published var accessibilityOK = false
    @Published var spotifyRunning = false

    var ready: Bool { spotifyOK }

    func refresh() {
        let status = Permissions.automationStatus(for: "com.spotify.client")
        // Treat "unknown" (Spotify never probed / not running) as not OK.
        spotifyOK = (status == .granted)
        accessibilityOK = Permissions.isAccessibilityGranted
        spotifyRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == "com.spotify.client"
        }
    }

    func refreshAndProbe() {
        refresh()
        Permissions.refreshAutomationStatus()
    }

    func askSpotify() {
        Permissions.requestSpotifyAutomation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.refresh()
        }
    }

    func askAccessibility() {
        Permissions.requestAccessibility()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refresh()
        }
    }
}

struct SetupView: View {
    @ObservedObject var model: SetupViewModel
    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Lingo")
                    .font(.system(size: 28, weight: .bold))
                Text("Приложение в строке меню (иконка слева от часов). Окна в Dock нет — это нормально.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Сначала выдай права — потом превью. Иначе оверлей/Spotify могут молчать.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 22)

            VStack(spacing: 12) {
                permissionRow(
                    title: "1. Automation → Spotify",
                    subtitle: model.spotifyRunning
                        ? "Нужно, чтобы читать трек и позицию"
                        : "Сначала открой Spotify, потом нажми кнопку",
                    ok: model.spotifyOK,
                    actionTitle: "Разрешить Spotify",
                    action: { model.askSpotify() },
                    settings: { Permissions.openAutomationSettings() }
                )

                permissionRow(
                    title: "2. Accessibility",
                    subtitle: "Для ⌘⇧L и надёжного Esc, если окно перехватит фокус",
                    ok: model.accessibilityOK,
                    actionTitle: "Разрешить Accessibility",
                    action: { model.askAccessibility() },
                    settings: { Permissions.openAccessibilitySettings() }
                )
            }

            Spacer(minLength: 18)

            HStack(spacing: 10) {
                Circle()
                    .fill(model.ready ? Color.green : Color.orange)
                    .frame(width: 8, height: 8)
                    .scaleEffect(pulse ? 1.15 : 1)
                Text(model.ready ? "Можно включать превью" : "Жду Automation для Spotify")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Обновить статус") { model.refresh() }
                    .buttonStyle(.borderless)
            }
            .padding(.top, 8)

            Button {
                model.refresh()
                guard model.ready else {
                    model.askSpotify()
                    return
                }
                NotificationCenter.default.post(name: .lingoStartPreviewFromSetup, object: nil)
                NSApp.keyWindow?.close()
            } label: {
                Text(model.ready ? "Открыть превью" : "Сначала права Spotify")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.ready)
            .padding(.top, 14)
        }
        .padding(24)
        .frame(width: 420, height: 500)
        .onAppear {
            model.refreshAndProbe()
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
        .onReceive(Timer.publish(every: 4.0, on: .main, in: .common).autoconnect()) { _ in
            model.refresh()
            Permissions.refreshAutomationStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lingoAutomationStatusChanged)) { _ in
            model.refresh()
        }
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        ok: Bool,
        actionTitle: String,
        action: @escaping () -> Void,
        settings: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: ok ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(ok ? .green : .secondary)
                    .font(.system(size: 18))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                Button("Системные настройки", action: settings)
                    .buttonStyle(.borderless)
            }
            .padding(.leading, 28)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension Notification.Name {
    static let lingoStartPreviewFromSetup = Notification.Name("lingo.startPreviewFromSetup")
    static let lingoAutomationStatusChanged = Notification.Name("lingo.automationStatusChanged")
}
