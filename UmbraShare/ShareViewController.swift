import SwiftUI
import UIKit
import UniformTypeIdentifiers
import RecipeKit

/// Instagram → Share → Umbra. Hands the link to Kitchen and closes at once; only a problem shows a card.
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

    /// Drops the link in Umbra's inbox and closes straight away. Reading the post and its photo
    /// happens in Umbra, so there's nothing to wait for here.
    private func save() async {
        guard let text = await sharedText(), LinkResolver.resolve(text) != nil else {
            state.phase = .failed("There's no link here to save. Share a post or a recipe page.")
            return
        }
        if SharedContainer.isShared {
            do {
                let file = RecipeFile.shared
                try file.inbox.add(text)
                // Recipes an older version saved where only this extension could see them.
                file.adopt(SharedContainer.privateFolder(named: "Kitchen"))
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                finish()
            } catch {
                state.phase = .failed("Couldn't save the link. Copy it and use + in Kitchen.")
            }
        } else if openUmbra(with: text) {
            finish()
        } else {
            state.phase = .failed("Umbra was installed without its shared folder. Copy the link and use + in Kitchen.")
        }
    }

    /// Without a shared folder the link goes to Umbra through its own address (umbra://save).
    private func openUmbra(with text: String) -> Bool {
        var components = URLComponents()
        components.scheme = "umbra"
        components.host = "save"
        components.queryItems = [URLQueryItem(name: "link", value: text)]
        guard let url = components.url else { return false }
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return true
            }
            responder = current.next
        }
        return false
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
        /// Nothing on screen: it's over before you'd read it.
        case working
        case failed(String)
        case kitchenOff
    }
    var phase: Phase = .working
}

private struct ShareView: View {
    let state: ShareState
    let close: () -> Void

    private let isLight: Bool
    private let ink, card, paper, mist, accent: Color

    init(state: ShareState, close: @escaping () -> Void) {
        self.state = state
        self.close = close
        // The theme you picked in Umbra.
        let colors = SharedContainer.shareColors
        isLight = colors.isLight
        ink = Self.color(colors.ink)
        card = Self.color(colors.line)
        paper = Self.color(colors.paper)
        mist = Self.color(colors.mist)
        accent = Self.color(colors.accent)
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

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
                case .working:
                    EmptyView()
                case .failed(let message):
                    Image(systemName: "exclamationmark.circle").font(.system(size: 34)).foregroundStyle(mist)
                    Text(message)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(paper)
                        .multilineTextAlignment(.center)
                    doneButton
                case .kitchenOff:
                    Image(systemName: "fork.knife").font(.system(size: 32, weight: .light)).foregroundStyle(accent)
                    Text("Kitchen is turned off.")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(paper)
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
        .background(Color.black.opacity(state.phase == .working ? 0 : 0.25).ignoresSafeArea())
        .opacity(state.phase == .working ? 0 : 1)
        .preferredColorScheme(isLight ? .light : .dark)
        .animation(.snappy, value: state.phase)
    }

    private var phaseKey: String {
        switch state.phase {
        case .working: return "working"
        case .failed: return "failed"
        case .kitchenOff: return "off"
        }
    }

    private var doneButton: some View {
        Button(action: close) {
            Text("DONE")
                .font(.system(size: 13, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(paper)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .overlay(Capsule().stroke(accent, lineWidth: 1))
        }
        .padding(.top, 4)
    }
}
