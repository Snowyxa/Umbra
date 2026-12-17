import SwiftUI

/// Asked once, the first time the Coach opens: download Umbra's own AI?
struct ModelOfferView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Spacer()
                Button {
                    model.localModel.markPrompted()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Theme.violet)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
            }

            Image(systemName: "sparkles")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.violet)

            VStack(alignment: .leading, spacing: 10) {
                Text("Get Umbra AI")
                    .font(.umbraWide(26))
                    .foregroundStyle(Theme.paper)
                Text("A free, open AI model that runs on your iPhone. It understands you much better, can log activities, set your alarm and answer questions about your sleep and training.")
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 12) {
                Point(symbol: "lock", text: "Runs on your phone. Nothing leaves it.")
                Point(symbol: "wifi.slash", text: "Works offline once it's downloaded.")
                Point(symbol: "arrow.down.circle", text: "One download of \(LocalModel.downloadSize). Use Wi-Fi.")
            }

            Spacer()

            Button {
                model.localModel.install()
                dismiss()
            } label: {
                Text("DOWNLOAD (\(LocalModel.downloadSize))")
                    .font(.umbraWide(14))
                    .tracking(1.4)
                    .foregroundStyle(Theme.paper)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Theme.violet, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("downloadModel")

            Button {
                model.localModel.markPrompted()
                dismiss()
            } label: {
                Text("Not now")
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.mist)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("notNowModel")

            Text("You can download or remove it later in Profile.")
                .font(.caption)
                .foregroundStyle(Theme.mist.opacity(0.7))
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .background(Theme.ink.ignoresSafeArea())
    }

    private struct Point: View {
        let symbol: String
        let text: String

        var body: some View {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.violet)
                    .frame(width: 22)
                Text(text)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.paper)
            }
        }
    }
}

/// A thin progress line under the Coach header while the model downloads.
struct ModelDownloadBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.localModel.state {
        case .downloading(let fraction):
            VStack(spacing: 6) {
                ProgressBar(fraction: fraction, color: Theme.violet)
                Text("Downloading Umbra AI · \(Int(fraction * 100))% · keep Umbra open")
                    .font(.caption2)
                    .foregroundStyle(Theme.mist)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        case .failed(let message):
            Button { model.localModel.install() } label: {
                Text(message + " Tap to retry.")
                    .font(.caption)
                    .foregroundStyle(Theme.paper)
            }
            .padding(.bottom, 8)
        case .notInstalled where !AppModel.isUITesting && !model.localModel.isInstalled:
            Button { model.localModel.install() } label: {
                Label("Download Umbra AI · \(LocalModel.downloadSize)", systemImage: "arrow.down.circle")
                    .font(.umbraWide(12, .semibold))
                    .foregroundStyle(Theme.violet)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .overlay(Capsule().stroke(Theme.violet.opacity(0.5), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("coachDownloadModel")
            .padding(.bottom, 8)
        default:
            EmptyView()
        }
    }
}
