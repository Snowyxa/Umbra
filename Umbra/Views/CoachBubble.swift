import SwiftUI
import UmbraKit

/// The Coach, next to the tab bar on every tab: a button made of the same glass, the same height and with a
/// name under its icon like the tabs, so it reads as one row. It knows which tab you're on.
/// The icon is Umbra's blade, or your own Coach picture. While the Coach thinks, the blade fills and empties.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model
    @AppStorage(AppIconPicker.storageKey) private var appIconID = AppIconPicker.currentID

    private static let width: CGFloat = 62

    var body: some View {
        Button(action: open) {
            VStack(spacing: 4) {
                icon
                    // Bigger than the tab icons, without making the row higher.
                    .frame(width: 28, height: 28)
                    .frame(height: 22)
                Text("Coach")
                    .font(.umbraWide(11, .semibold))
                    .foregroundStyle(Theme.paper)
            }
            .padding(.vertical, 10)
            .frame(width: Self.width)
            .background(.ultraThinMaterial, in: Capsule())
            .background(Theme.cardRaised.opacity(0.7), in: Capsule())
            .overlay(Capsule().stroke(Theme.accent.opacity(0.45), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(CoachButtonStyle())
        .accessibilityLabel("Coach")
        .accessibilityHint("Chat with Umbra's coach")
        .accessibilityIdentifier("coachBubble")
    }

    @ViewBuilder
    private var icon: some View {
        if model.isThinking {
            UmbraLoader(size: 28)
        } else if model.avatar.isCustom {
            OwnAvatar().clipShape(Circle())
        } else {
            Image(uiImage: Theme.logoMark(appIconID: appIconID))
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        }
    }
}

/// Gives way a little under your finger, so you feel the tap landed.
private struct CoachButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
