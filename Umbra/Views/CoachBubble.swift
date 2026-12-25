import SwiftUI
import UmbraKit

/// The Coach, in a small circle at the end of the tab bar. Tap to chat; it knows which tab you're on.
/// Settings → Coach chooses between her face close up and the whole cat. The cat stays in her place: no diving, no moving sideways.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    private static let side: CGFloat = 38
    /// The drawing is 36 pixels, so 36 points keeps every pixel the same size.
    private static let catSize: CGFloat = 36
    /// Close up, moved down so both ears fit inside the circle.
    private static let closeUpSize: CGFloat = 48
    private static let closeUpDrop: CGFloat = 5

    var body: some View {
        Button(action: open) {
            avatar
                .frame(width: Self.side, height: Self.side)
                .background(Theme.accent.opacity(0.3))
                .background(Theme.ink)
                .clipShape(Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Coach")
        .accessibilityHint("Chat with Umbra's coach")
        .accessibilityIdentifier("coachBubble")
    }

    @ViewBuilder
    private var avatar: some View {
        if model.avatar.isCustom {
            picture(size: Self.side)
        } else if model.settings.coachButtonStyle == .closeUp {
            picture(size: Self.closeUpSize)
                .offset(y: Self.closeUpDrop)
        } else {
            // The drawing has more empty rows above her than below: this puts her in the middle.
            picture(size: Self.catSize).offset(y: -1)
        }
    }

    @ViewBuilder
    private func picture(size: CGFloat) -> some View {
        if model.isThinking {
            // Behind the open chat nobody sees it move.
            CoachAvatar(mood: .thinking, size: size, animated: !model.coachOpen)
        } else {
            SittingAvatar(cue: model.visibleTab.rawValue)
                .frame(width: size, height: size)
        }
    }
}
