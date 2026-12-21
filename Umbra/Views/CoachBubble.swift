import SwiftUI
import UmbraKit

/// The Coach, floating above every tab. Tap to chat; it knows which tab you're on.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(action: open) {
            CoachAvatar(mood: model.isThinking ? .thinking : .idle, size: 42, animated: model.isThinking)
                .frame(width: 62, height: 62)
                .background(.ultraThinMaterial, in: Circle())
                .background(Theme.cardRaised.opacity(0.75), in: Circle())
                .overlay(Circle().stroke(Theme.hairline, lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Coach")
        .accessibilityHint("Chat with Umbra's coach")
        .accessibilityIdentifier("coachBubble")
    }
}
