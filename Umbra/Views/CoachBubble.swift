import SwiftUI
import UmbraKit

/// The Coach, in a small circle at the end of the tab bar. Tap to chat; it knows which tab you're on.
/// Settings → Appearance chooses between the animal's face close up and all of it. It stays in its place: no diving, no moving sideways.
struct CoachBubble: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    private static let side: CGFloat = 38
    /// The drawing is 36 pixels, so 36 points keeps every pixel the same size.
    private static let wholeSize: CGFloat = 36
    /// Close up, moved down so both ears fit inside the circle.
    private static let closeUpSize: CGFloat = 48
    private static let closeUpDrop: CGFloat = 5

    var body: some View {
        Button(action: open) {
            avatar
                .frame(width: Self.side, height: Self.side)
                .background { CoachBackdropView(backdrop: model.settings.coachBackdrop) }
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
        if model.settings.coachButtonStyle == .closeUp {
            picture(size: Self.closeUpSize)
                .offset(y: Self.closeUpDrop)
        } else {
            // The drawing has more empty rows above it than below: this puts it in the middle.
            picture(size: Self.wholeSize).offset(y: -1)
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

/// What's behind the animal: a little scene drawn with pixels as big as its own, or a plain colour.
struct CoachBackdropView: View {
    let backdrop: CoachBackdrop
    @Environment(AppModel.self) private var model

    var body: some View {
        if let file = backdrop.file(for: model.settings.coachAnimal), let scene = UIImage(named: file) {
            Image(uiImage: scene).interpolation(.none).resizable()
        } else if case .color(let hex) = backdrop {
            Color(hex: hex)
        } else {
            Theme.accent.opacity(0.28).background(Theme.ink)
        }
    }
}

/// Settings row of backdrops: your Coach on each of them, and a colour of your own.
struct CoachBackdropPicker: View {
    @Environment(AppModel.self) private var model

    private static let side: CGFloat = 57

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Background")
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            ScrollView(.horizontal) {
                HStack(spacing: 16) {
                    ForEach(CoachBackdrop.choices, id: \.self) { choice($0) }
                }
                .padding(4)
            }
            .scrollIndicators(.hidden)
            ColorPicker(selection: ownColor, supportsOpacity: false) {
                Text("Your own colour")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
            }
            .padding(.top, 4)
            .accessibilityIdentifier("backdrop-color")
        }
        .padding(.vertical, 16)
    }

    private var ownColor: Binding<Color> {
        Binding(
            get: { if case .color(let hex) = model.settings.coachBackdrop { return Color(hex: hex) } else { return Theme.accent } },
            set: { model.settings.coachBackdrop = .color($0.hex) }
        )
    }

    private func choice(_ backdrop: CoachBackdrop) -> some View {
        let isSelected = model.settings.coachBackdrop == backdrop
        return Button { withAnimation(.snappy) { model.settings.coachBackdrop = backdrop } } label: {
            VStack(spacing: 8) {
                ZStack {
                    CoachBackdropView(backdrop: backdrop)
                    // One still drawing: thirteen moving animals in a row would be a bit much.
                    if let animal = model.settings.coachAnimal.picture()?.frame(at: 0) {
                        Image(uiImage: animal).interpolation(.none).resizable()
                            .frame(width: 72, height: 72)
                            .offset(y: 7)
                    }
                }
                .frame(width: Self.side, height: Self.side)
                .clipShape(Circle())
                .overlay(Circle().stroke(isSelected ? Theme.accent : .clear, lineWidth: 2).padding(-4))
                Text(backdrop.title)
                    .font(.umbraWide(11, .semibold))
                    .foregroundStyle(isSelected ? Theme.paper : Theme.mist)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(backdrop.title) background")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("backdrop-\(backdrop.word)")
    }
}
