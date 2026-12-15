import SwiftUI
import UmbraKit

/// The Companion tab: a chat where you ask Umbra to change things in plain words.
/// Today it understands a set of requests (alarm, sleep goal, your numbers).
/// A real AI model can later take over the understanding part.
struct CompanionView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Image("LogoMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30, height: 30)
                Text("COMPANION")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
            }
            .padding(.top, 10)
            .padding(.bottom, 12)

            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.chat) { message in
                            Bubble(message: message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.chat.count) { _, _ in
                    if let last = model.chat.last {
                        withAnimation(.snappy) { reader.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(CompanionReply.suggestions, id: \.self) { suggestion in
                        Button { send(suggestion) } label: {
                            Text(suggestion)
                                .font(.umbraWide(13, .semibold))
                                .foregroundStyle(Theme.paper)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .background(Theme.card, in: Capsule())
                                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("chip-\(suggestion)")
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .padding(.bottom, 10)

            HStack(spacing: 10) {
                TextField("Ask or tell Umbra…", text: $draft, axis: .vertical)
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.paper)
                    .lineLimit(1...4)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { send(draft) }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
                    .accessibilityIdentifier("companionInput")

                Button { send(draft) } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(draft.isEmpty ? Theme.mist : Theme.violet, in: Circle())
                }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Send")
                .accessibilityIdentifier("companionSend")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear { model.startChatIfNeeded() }
        .accessibilityIdentifier("companionPage")
    }

    private func send(_ text: String) {
        withAnimation(.snappy) { model.ask(text) }
        draft = ""
        typing = false
    }
}

private struct Bubble: View {
    let message: AppModel.ChatMessage

    var body: some View {
        HStack {
            if message.fromUser { Spacer(minLength: 48) }
            Text(message.text)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.paper)
                .lineSpacing(3)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    message.fromUser ? Theme.violet.opacity(0.28) : Theme.card,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(message.fromUser ? Theme.violet.opacity(0.5) : Theme.hairline, lineWidth: 1)
                )
                .accessibilityIdentifier(message.fromUser ? "bubble-user" : "bubble-companion")
            if !message.fromUser { Spacer(minLength: 48) }
        }
    }
}
