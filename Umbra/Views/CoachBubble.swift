import SwiftUI
import UmbraKit

/// The Coach, next to the tab bar on every tab. No circle around it: the cat sits on the same line as the bar.
/// The whole square is the button, so a tap always lands. It knows which tab you're on.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    private static let side: CGFloat = 62
    /// The cat's drawing is 36 pixels, so 72 points keeps every pixel the same size.
    private static let catSize: CGFloat = 72

    var body: some View {
        Button(action: open) {
            ZStack(alignment: .bottom) {
                // A soft shadow under her feet, so she sits on something.
                Ellipse()
                    .fill(Theme.shadow)
                    .frame(width: 48, height: 9)
                    .blur(radius: 4)
                    .offset(y: 3)
                if model.avatar.isCustom {
                    avatar(size: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    // The drawing has two empty rows (4 points) under her feet.
                    avatar(size: Self.catSize)
                        .offset(y: 4)
                }
            }
            .frame(width: Self.side, height: Self.side, alignment: .bottom)
            .contentShape(Rectangle())
        }
        .buttonStyle(CoachButtonStyle())
        .accessibilityLabel("Coach")
        .accessibilityHint("Chat with Umbra's coach")
        .accessibilityIdentifier("coachBubble")
    }

    @ViewBuilder
    private func avatar(size: CGFloat) -> some View {
        if model.isThinking {
            CoachAvatar(mood: .thinking, size: size)
        } else {
            SittingAvatar(cue: model.visibleTab.rawValue)
                .frame(width: size, height: size)
        }
    }
}

/// Gives way a little under your finger, so you feel the tap landed.
private struct CoachButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1, anchor: .bottom)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
