import SwiftUI
import UmbraKit

/// The Coach, floating above every tab. Tap to chat; it knows which tab you're on.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Button(action: open) {
            Group {
                if model.isThinking || model.avatar.isCustom {
                    CoachAvatar(mood: model.isThinking ? .thinking : .idle, size: 44, animated: model.isThinking)
                } else {
                    GhostInBubble(size: 58, hop: model.visibleTab.rawValue)
                }
            }
                .frame(width: 62, height: 62)
                .background(.ultraThinMaterial, in: Circle())
                .background(Theme.cardRaised.opacity(0.75), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Coach")
        .accessibilityHint("Chat with Umbra's coach")
        .accessibilityIdentifier("coachBubble")
    }
}
