import SwiftUI
import UmbraKit

/// The Coach, in a round button next to the tab bar on every tab. Tap to chat; it knows which tab you're on.
/// The circle and its size are the ones from the first version (with the ghost), which the user liked best.
/// Settings → Coach chooses between her face close up and the whole cat. The cat stays in her place: no diving, no moving sideways.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    private static let side: CGFloat = 62
    /// The drawing is 36 pixels, so 48 points keeps every pixel the same size. The cat herself is then
    /// 39 points high, like the ghost was.
    private static let catSize: CGFloat = 48
    /// Close up: 2 points for every pixel, moved down so both ears fit inside the circle.
    private static let closeUpSize: CGFloat = 72
    private static let closeUpDrop: CGFloat = 6

    var body: some View {
        Button(action: open) {
            avatar
                .frame(width: Self.side, height: Self.side)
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

    @ViewBuilder
    private var avatar: some View {
        if model.avatar.isCustom {
            picture(size: 44).clipShape(Circle())
        } else if model.settings.coachButtonStyle == .closeUp {
            picture(size: Self.closeUpSize)
                .offset(y: Self.closeUpDrop)
                .frame(width: Self.side, height: Self.side)
                .clipShape(Circle())
        } else {
            // The drawing has more empty rows above her than below: this puts her in the middle.
            picture(size: Self.catSize).offset(y: -2)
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
