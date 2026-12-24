import SwiftUI
import UmbraKit

/// The Coach chat, opened from the floating bubble on any tab. Ask Umbra to change things in
/// plain words; it knows which tab you came from.
struct CompanionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var dictation = Dictation()
    @FocusState private var typing: Bool

    private var headerMood: CoachAvatar.Mood {
        if model.isStreaming { return .talking }
        return model.isThinking ? .thinking : .idle
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                CoachAvatar(mood: headerMood, size: 52)
                    .accessibilityIdentifier("coachAvatar")
                Text("COACH")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                CoachModelLabel()
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .topLeading) {
                Button { model.coachOpen = false } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
                .accessibilityIdentifier("closeCoach")
                .padding(.leading, 12)
            }
            .overlay(alignment: .topTrailing) {
                Button { withAnimation(.snappy) { model.clearChat() } } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("New chat")
                .accessibilityIdentifier("newChat")
                .padding(.trailing, 12)
            }
            .padding(.top, 18)
            .padding(.bottom, 12)

            if model.coachNeedsModel {
                ModelGate()
                    .transition(.opacity)
            } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(model.chat) { message in
                            Bubble(message: message)
                                .id(message.id)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        if model.isThinking, !model.isStreaming || model.aiStatus != nil {
                            AIWorkingView(status: model.aiStatus ?? "Thinking…")
                                .id("thinking")
                                .transition(.opacity)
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
                    // One moment later, when the new bubble has its real height: otherwise a long
                    // answer ends up half behind the buttons.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(60))
                        guard let last = model.chat.last else { return }
                        withAnimation(.snappy) { reader.scrollTo(last.id, anchor: .bottom) }
                    }
                }
                // An answer that's still being written grows: keep its end in view.
                .onChange(of: model.chat.last?.text) { _, _ in
                    guard model.isStreaming, let last = model.chat.last else { return }
                    reader.scrollTo(last.id, anchor: .bottom)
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

            if dictation.state == .recording || dictation.state == .transcribing || dictation.state == .failed {
                DictationBar(dictation: dictation)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 10)
            } else {
                inputRow
            }

            if dictation.state == .denied || dictation.state == .unavailable {
                Text(dictation.state == .denied
                     ? "Allow the microphone for Umbra in Settings to talk."
                     : "The microphone isn't available right now.")
                    .font(.caption)
                    .foregroundStyle(Theme.mist)
                    .padding(.bottom, 8)
            }
            }
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear {
            model.startChatIfNeeded()
            model.coachAppeared()
        }
        .onDisappear {
            dictation.cancel()
            model.coachDisappeared()
        }
        // A swipe down must not throw away what you're saying.
        .interactiveDismissDisabled(dictation.isActive)
        .onChange(of: dictation.heard) { _, _ in
            // Added to the field, not sent: read it over first.
            guard let text = dictation.take() else { return }
            let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            draft = typed.isEmpty ? text : "\(typed) \(text)"
        }
        .animation(.snappy, value: model.chat.count)
        .animation(.snappy, value: model.coachNeedsModel)
    }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask or tell Umbra…", text: $draft, axis: .vertical)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.paper)
                .lineLimit(1...8)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit { send(draft) }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Theme.hairline, lineWidth: 1))
                .accessibilityIdentifier("companionInput")

            // Always there, so you can add more to what's in the field.
            Button {
                typing = false
                Task { await dictation.start() }
            } label: {
                Image(systemName: "mic.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                    .frame(width: 44, height: 44)
                    .background(Theme.cardRaised, in: Circle())
            }
            .accessibilityLabel("Talk")
            .accessibilityIdentifier("companionMic")

            if !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .background(model.isThinking ? Theme.mist : Theme.accent, in: Circle())
                }
                .disabled(model.isThinking)
                .accessibilityLabel("Send")
                .accessibilityIdentifier("companionSend")
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private func send(_ text: String) {
        let message = text
        draft = ""
        typing = false
        model.send(message)
    }
}

/// Takes the text field's place while you talk: ✕ throws it away, ✓ turns it into text.
private struct DictationBar: View {
    let dictation: Dictation

    var body: some View {
        HStack(spacing: 10) {
            button("xmark", "Discard recording", Theme.paper, Theme.cardRaised) { dictation.cancel() }

            HStack(spacing: 10) {
                switch dictation.state {
                case .recording:
                    HStack(spacing: 2) {
                        ForEach(Array(dictation.levels.enumerated()), id: \.offset) { _, level in
                            Capsule()
                                .fill(Theme.accent)
                                .frame(width: 3, height: 3 + 23 * level)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .clipped()
                    Text(String(format: "%d:%02d", dictation.seconds / 60, dictation.seconds % 60))
                        .monospacedDigit()
                case .transcribing:
                    ProgressView()
                    Text("Writing it out…")
                        .frame(maxWidth: .infinity, alignment: .leading)
                default:
                    Text("Didn't work. Recording kept.")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.umbraWide(14, .medium))
            .foregroundStyle(Theme.mist)
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().stroke(Theme.accent.opacity(0.5), lineWidth: 1))

            if dictation.state == .recording {
                button("checkmark", "Done talking", Theme.ink, Theme.accent) { dictation.finish() }
            } else if dictation.state == .failed {
                button("arrow.clockwise", "Try again", Theme.ink, Theme.accent) { dictation.retry() }
            }
        }
    }

    private func button(_ symbol: String, _ label: String, _ color: Color, _ fill: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(fill, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

/// One small line under COACH: which model answers and how smart it is. Tap it to switch.
/// While the model is starting, downloading or broken, it says that instead.
private struct CoachModelLabel: View {
    @Environment(AppModel.self) private var model

    private var variant: LocalModel.Variant { model.localModel.variant }
    /// Downloaded and fine: awake, or asleep to save battery.
    private var showsModel: Bool {
        guard model.usesAI else { return false }
        return model.localModel.state == .ready || model.localModel.state == .notInstalled
    }
    /// With one model to choose from there is nothing to switch. Not during an answer: switching deletes the model in use.
    private var canSwitch: Bool {
        guard model.usesAI, !model.isThinking else { return false }
        return LocalModel.canRunSmarter || variant == .smarter
    }

    var body: some View {
        if canSwitch {
            Menu {
                Section("Runs on your iPhone. Switching downloads the other one.") {
                    ForEach(LocalModel.Variant.allCases) { option in
                        Button { model.switchModel(to: option) } label: {
                            if option == variant {
                                Label("\(option.title) · \(option.displayName)", systemImage: "checkmark")
                            } else {
                                Text("\(option.title) · \(option.displayName)")
                            }
                            Text(option == variant ? option.summary : "\(option.summary) · \(option.downloadSize) download")
                        }
                    }
                }
            } label: { line }
            .accessibilityIdentifier("coachModel")
        } else {
            line
        }
    }

    private var line: some View {
        HStack(spacing: 6) {
            if showsModel {
                HStack(spacing: 3) {
                    ForEach(1...LocalModel.Variant.mostSmart, id: \.self) { level in
                        Circle()
                            .fill(level <= variant.smartness ? Theme.accent : Theme.mist.opacity(0.35))
                            .frame(width: 6, height: 6)
                    }
                }
                Text("\(variant.title) · \(variant.displayName)")
            } else {
                Circle()
                    .fill(model.usesAI ? Theme.connected : Theme.mist)
                    .frame(width: 6, height: 6)
                Text(model.companionStatus)
            }
            if canSwitch {
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
            }
        }
        .font(.caption2)
        .foregroundStyle(Theme.mist)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsModel ? "Model: \(variant.title), \(variant.displayName). Smartness \(variant.smartness) of \(LocalModel.Variant.mostSmart)" : model.companionStatus)
        .accessibilityIdentifier("companionStatus")
    }
}

private struct Bubble: View {
    let message: AppModel.ChatMessage

    @Environment(AppModel.self) private var model

    var body: some View {
        if let card = message.card {
            ActionCardView(card: card) {
                if let day = card.day { model.show(day: day) }
            }
        } else {
            textBubble
        }
    }

    private var textBubble: some View {
        HStack {
            if message.fromUser { Spacer(minLength: 48) }
            Text(message.text)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.paper)
                .lineSpacing(3)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    message.fromUser ? Theme.accent.opacity(0.28) : Theme.card,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(message.fromUser ? Theme.accent.opacity(0.5) : Theme.hairline, lineWidth: 1)
                )
                .accessibilityIdentifier(message.fromUser ? "bubble-user" : "bubble-companion")
            if !message.fromUser { Spacer(minLength: 48) }
        }
    }
}

/// While the AI works: a softly turning orb and what it's doing right now.
private struct AIWorkingView: View {
    let status: String

    var body: some View {
        HStack(spacing: 12) {
            CoachAvatar(mood: .thinking, size: 32)

            Text(status)
                .font(.umbraWide(14, .medium))
                .foregroundStyle(Theme.mist)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: status)
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(status)
        .accessibilityIdentifier("aiWorking")
    }
}

/// "Added tennis · yesterday, 17:00–19:00". Tap opens that day on Home.
private struct ActionCardView: View {
    let card: AppModel.ChatMessage.Card
    let open: () -> Void

    var body: some View {
        HStack {
            Button(action: open) {
                HStack(spacing: 10) {
                    Image(systemName: card.symbol)
                        .font(.system(size: 18))
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(card.title)
                            .font(.umbraWide(14, .semibold))
                            .foregroundStyle(Theme.paper)
                        if !card.detail.isEmpty {
                            Text(card.detail)
                                .font(.umbraWide(13, .medium))
                                .foregroundStyle(Theme.mist)
                        }
                    }
                    if card.day != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mist)
                            .padding(.leading, 4)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.accent.opacity(0.4), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(card.day == nil)
            .accessibilityIdentifier("actionCard")
            Spacer(minLength: 48)
        }
    }
}
