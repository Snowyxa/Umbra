import SwiftUI
import UIKit
import UniformTypeIdentifiers
import RecipeKit

/// Instagram → Share → Umbra. Reads the shared link and saves the recipe into Kitchen.
/// iOS decides whether the extension shows in the Share sheet, so when Kitchen is
/// switched off we just say so instead of saving.
final class ShareViewController: UIViewController {
    private let state = ShareState()

    // Show over the app instead of as a big sheet, so only the small card is visible.
    override init(nibName: String?, bundle: Bundle?) {
        super.init(nibName: nibName, bundle: bundle)
        modalPresentationStyle = .overFullScreen
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        modalPresentationStyle = .overFullScreen
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let host = UIHostingController(rootView: ShareView(state: state) { [weak self] in self?.finish() })
        host.view.backgroundColor = .clear
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        guard SharedContainer.kitchenEnabled else {
            state.phase = .kitchenOff
            return
        }
        Task { await save() }
    }

    private func save() async {
        guard let text = await sharedText() else {
            state.phase = .failed("Nothing to save here. Share a post or a link.")
            return
        }
        do {
            let recipe = try await RecipeImporter(file: .shared).importRecipe(from: text)
            state.phase = .saved(recipe.title, RecipeFile.shared.imageURL(recipe.imageFile ?? ""))
            try? await Task.sleep(for: .seconds(1.6))
            finish()
        } catch {
            state.phase = .failed(error.localizedDescription)
        }
    }

    /// The link (or text holding a link) that the other app shared.
    private func sharedText() async -> String? {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                return url.absoluteString
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                return text
            }
        }
        // Some apps put the link only in the item's text.
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        return items.compactMap { $0.attributedContentText?.string }.first { $0.contains("http") }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}

@MainActor
@Observable
final class ShareState {
    enum Phase: Equatable {
        case saving
        case saved(String, URL)
        case failed(String)
        case kitchenOff
    }
    var phase: Phase = .saving
}

private struct ShareView: View {
    let state: ShareState
    let close: () -> Void

    private let ink = Color(red: 0x0E / 255, green: 0x0F / 255, blue: 0x12 / 255)
    private let card = Color(red: 0x16 / 255, green: 0x18 / 255, blue: 0x1D / 255)
    private let mist = Color(red: 0x8A / 255, green: 0x8C / 255, blue: 0x96 / 255)
    private let accent = Color(red: 0x2E / 255, green: 0xA8 / 255, blue: 0xFF / 255)

    var body: some View {
        VStack {
            Spacer()
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            VStack(spacing: 18) {
                HStack {
                    Text("UMBRA · KITCHEN")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1.6)
                        .foregroundStyle(mist)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(accent)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Close")
                }

                VStack(spacing: 18) {
                switch state.phase {
                case .saving:
                    ProgressView().tint(.white).padding(.vertical, 10)
                    Text("Saving recipe…").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
                case .saved(let title, let image):
                    if let photo = UIImage(contentsOfFile: image.path) {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 96, height: 96)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 40)).foregroundStyle(accent)
                    }
                    Text("Saved to Kitchen").font(.system(size: 13, weight: .semibold)).foregroundStyle(accent)
                    Text(title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                case .failed(let message):
                    Image(systemName: "exclamationmark.circle").font(.system(size: 34)).foregroundStyle(mist)
                    Text(message)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                    doneButton
                case .kitchenOff:
                    Image(systemName: "fork.knife").font(.system(size: 32, weight: .light)).foregroundStyle(accent)
                    Text("Kitchen is turned off.")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                    Text("Turn it on in Settings.")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(mist)
                    doneButton
                }
                }
                // One state at a time: the old one leaves at once, the new one fades in.
                .id(phaseKey)
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.05)), removal: .identity))
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(card, lineWidth: 1))
            .padding(12)
        }
        .background(Color.black.opacity(0.25).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .animation(.snappy, value: state.phase)
    }

    private var phaseKey: String {
        switch state.phase {
        case .saving: return "saving"
        case .saved: return "saved"
        case .failed: return "failed"
        case .kitchenOff: return "off"
        }
    }

    private var doneButton: some View {
        Button(action: close) {
            Text("DONE")
                .font(.system(size: 13, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .overlay(Capsule().stroke(accent, lineWidth: 1))
        }
        .padding(.top, 4)
    }
}
