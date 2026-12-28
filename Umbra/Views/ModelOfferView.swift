import SwiftUI
import UmbraKit

/// Fills the middle of the Coach until Umbra AI is on the phone. The Coach only chats
/// with Umbra's own model, so this is the one thing to do first.
struct ModelGate: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let local = model.localModel
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.accent)
                .symbolEffect(.pulse, isActive: isBusy(local.state))

            switch local.state {
            case .downloading(let fraction):
                title("Downloading Umbra AI")
                VStack(spacing: 8) {
                    ProgressBar(fraction: fraction, color: Theme.accent)
                    Text("\(Int(fraction * 100))% · keep Umbra open")
                        .font(.umbraNumber(13))
                        .foregroundStyle(Theme.mist)
                }
                .padding(.horizontal, 12)
                .accessibilityIdentifier("modelProgress")
            case .loading:
                title("Starting Umbra AI")
                ProgressView().tint(Theme.mist)
            case .failed(let message):
                title("That didn't work")
                body(message)
                actionButton("TRY AGAIN") { local.install() }
                if local.variant != .light {
                    Button {
                        model.switchModel(to: .light)
                    } label: {
                        Text("Use the lightest model · \(LocalModel.Variant.light.downloadSize)")
                            .font(.umbraWide(13, .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("useStandardModel")
                }
            default:
                title("Get Umbra AI")
                body(local.lostLarge
                     ? "The Large model is gone: Standard does as well or better, and is smaller. Download it once to go on."
                     : "The Coach runs on a free, open AI model that lives on your iPhone. Download it once to start chatting.")
                VStack(alignment: .leading, spacing: 12) {
                    Point(symbol: "lock", text: "Runs on your phone. Nothing leaves it.")
                    Point(symbol: "wifi.slash", text: "Works offline after the download.")
                    Point(symbol: "arrow.down.circle", text: "One download, best on Wi-Fi.")
                    Point(symbol: "character.bubble", text: "Speaks English only.")
                }
                actionButton("DOWNLOAD · \(LocalModel.Variant.mini.downloadSize)") {
                    local.choose(.mini)
                    local.install()
                }
                .accessibilityIdentifier("downloadModel")
                Button {
                    local.choose(.light)
                    local.install()
                } label: {
                    Text("Or the lightest one, also Dutch · \(LocalModel.Variant.light.downloadSize)")
                        .font(.umbraWide(13, .semibold))
                        .foregroundStyle(Theme.mist)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("downloadLightModel")
            }
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: local.state)
    }

    private func isBusy(_ state: LocalModel.State) -> Bool {
        switch state {
        case .downloading, .loading: return true
        default: return false
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(22))
            .foregroundStyle(Theme.paper)
            .multilineTextAlignment(.center)
    }

    private func body(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(15, .medium))
            .foregroundStyle(Theme.mist)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func actionButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.umbraWide(14))
                .tracking(1.4)
                .foregroundStyle(Theme.paper)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    private struct Point: View {
        let symbol: String
        let text: String

        var body: some View {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 22)
                Text(text)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.paper)
            }
        }
    }
}
