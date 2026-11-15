import SwiftUI

/// First-launch: paste Spotify Client ID. Nothing else.
struct SetupScreen: View {
    var onSaved: () -> Void

    @State private var clientID = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                Text("Lingo")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.white)

                Text("Вставь Spotify Client ID")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))

                TextField("Client ID", text: $clientID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 16, weight: .regular, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .focused($focused)
                    .padding(.horizontal, 28)

                Button {
                    Config.saveClientID(clientID)
                    guard Config.isSpotifyConfigured else { return }
                    onSaved()
                } label: {
                    Text("Далее")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(canContinue ? .black : .white.opacity(0.25))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(canContinue ? Color.white : Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(!canContinue)
                .padding(.horizontal, 28)

                VStack(spacing: 6) {
                    Text("Dashboard → Redirect URI")
                        .foregroundStyle(.white.opacity(0.28))
                    Text("lyricnow://callback")
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                    Text("Bundle ID: \(Config.spotifyBundleIDHelp)")
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.28))
                        .padding(.top, 4)
                }
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)

                Spacer()
            }
        }
        .onAppear {
            clientID = Config.spotifyClientID
            focused = true
        }
    }

    private var canContinue: Bool {
        clientID.trimmingCharacters(in: .whitespacesAndNewlines).count >= 16
    }
}
