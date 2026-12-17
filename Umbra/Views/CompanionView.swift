import SwiftUI
import UmbraKit

/// The Companion tab: a chat where you ask Umbra to change things in plain words.
/// Today it understands a set of requests (alarm, sleep goal, your numbers).
/// A real AI model can later take over the understanding part.
struct CompanionView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @State private var speech = SpeechRecognizer()
    @FocusState private var typing: Bool
    @State private var offeringModel = false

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
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.usesAI ? Theme.connected : Theme.mist)
                        .frame(width: 6, height: 6)
                    Text(model.companionStatus)
                        .font(.caption2)
                        .foregroundStyle(Theme.mist)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("companionStatus")
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topTrailing) {
                Button { withAnimation(.snappy) { model.clearChat() } } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.violet)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New chat")
                .accessibilityIdentifier("newChat")
                .padding(.trailing, 12)
            }
            .padding(.top, 10)
            .padding(.bottom, 12)

            ModelDownloadBar()

            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.chat) { message in
                            Bubble(message: message)
                                .id(message.id)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        if model.isThinking {
                            ThinkingDots()
                                .id("thinking")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.isThinking) { _, thinking in
                    if thinking { withAnimation(.snappy) { reader.scrollTo("thinking", anchor: .bottom) } }
                }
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
                TextField(speech.isRecording ? "Listening…" : "Ask or tell Umbra…", text: $draft, axis: .vertical)
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.paper)
                    .lineLimit(1...4)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { send(draft) }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(speech.isRecording ? Theme.violet : Theme.hairline, lineWidth: 1))
                    .accessibilityIdentifier("companionInput")

                if draft.trimmingCharacters(in: .whitespaces).isEmpty || speech.isRecording {
                    // Tap to talk; tap again to stop and send.
                    Button(action: toggleRecording) {
                        Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(speech.isRecording ? Theme.ink : Theme.paper)
                            .frame(width: 44, height: 44)
                            .background(speech.isRecording ? Theme.crimson : Theme.cardRaised, in: Circle())
                            .symbolEffect(.pulse, isActive: speech.isRecording)
                    }
                    .accessibilityLabel(speech.isRecording ? "Stop and send" : "Talk")
                    .accessibilityIdentifier("companionMic")
                } else {
                    Button { send(draft) } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                            .background(model.isThinking ? Theme.mist : Theme.violet, in: Circle())
                    }
                    .disabled(model.isThinking)
                    .accessibilityLabel("Send")
                    .accessibilityIdentifier("companionSend")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            if speech.state == .denied || speech.state == .unavailable {
                Text(speech.state == .denied
                     ? "Allow the microphone and speech recognition for Umbra in Settings to talk."
                     : "Speech recognition isn't available right now.")
                    .font(.caption)
                    .foregroundStyle(Theme.mist)
                    .padding(.bottom, 8)
            }
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear {
            model.startChatIfNeeded()
            model.prewarmAI()
            // The first time: offer Umbra's own AI.
            if model.localModel.shouldPrompt { offeringModel = true }
        }
        .sheet(isPresented: $offeringModel) {
            ModelOfferView()
                .presentationDetents([.large])
                .presentationBackground(Theme.ink)
        }
        .onChange(of: speech.transcript) { _, heard in
            if speech.isRecording { draft = heard }
        }
        .animation(.snappy, value: model.chat.count)
    }

    private func send(_ text: String) {
        let message = text
        draft = ""
        typing = false
        Task { await model.ask(message) }
    }

    private func toggleRecording() {
        if speech.isRecording {
            let heard = speech.stop()
            send(heard)
        } else {
            typing = false
            Task { await speech.start() }
        }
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

/// Three dots that pulse while the AI is answering.
private struct ThinkingDots: View {
    var body: some View {
        HStack {
            TimelineView(.animation) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                HStack(spacing: 6) {
                    ForEach(0..<3) { index in
                        Circle()
                            .fill(Theme.mist)
                            .frame(width: 7, height: 7)
                            .opacity(0.35 + 0.65 * max(0, sin(t * 4 - Double(index) * 0.7)))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            Spacer()
        }
        .accessibilityLabel("Thinking")
    }
}
