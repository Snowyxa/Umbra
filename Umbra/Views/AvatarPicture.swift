import SwiftUI
import UmbraKit

/// The Coach's animal: the one you picked, or a given one (for the picker).
struct AvatarPicture: View {
    /// Which moment of the animation to show. 0 = it sits and looks at you.
    var time: TimeInterval = 0
    /// With a moving mouth and a waving paw, for while the Coach answers.
    var talks = false
    var animal: CoachAnimal?
    @Environment(AppModel.self) private var model

    var body: some View {
        if let picture = (animal ?? model.settings.coachAnimal).picture(talks: talks) {
            Image(uiImage: picture.frame(at: time))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// Twelve drawings a second (that's all there are), and none when it has to be still.
private struct AvatarSchedule: TimelineSchedule {
    let isStill: Bool

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if isStill || mode == .lowFrequency { return AnySequence([date]) }
        return AnySequence(sequence(first: date) { $0.addingTimeInterval(1.0 / 12) })
    }
}

/// The Coach button's picture. It stays in its place: the animal sways its tail, blinks, looks around, and smiles when
/// you change tabs. Still when Umbra isn't on screen, motion is reduced or the iPhone is in Low Power Mode.
struct SittingAvatar: View {
    /// Changing this makes it smile.
    var cue: String = ""
    var animal: CoachAnimal?
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// Where in the loop the smile is (see `sitting` in design/companions/make.py).
    private static let smileAt = 8.0

    private var isStill: Bool { reduceMotion || AppModel.isUITesting || phase != .active || model.coachOpen || PowerSaver.shared.isOn }

    var body: some View {
        TimelineView(AvatarSchedule(isStill: isStill)) { timeline in
            AvatarPicture(time: isStill ? 0 : max(0, timeline.date.timeIntervalSince(start)), animal: animal)
        }
        .onChange(of: cue) { start = Date().addingTimeInterval(-Self.smileAt) }
        .accessibilityHidden(true)
    }
}
