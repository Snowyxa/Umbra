import SwiftUI

/// The Coach's look: the picture you chose (a still image or a GIF), or Umbra's own cat.
struct AvatarPicture: View {
    /// Which moment of the animation to show. 0 = the cat sits and looks at you.
    var time: TimeInterval = 0
    /// The cat that sneaks around and dives into her shadow, instead of the one that sits still.
    var roams = false
    /// The cat with a moving mouth and a waving paw, for while the Coach answers.
    var talks = false
    @Environment(AppModel.self) private var model

    var body: some View {
        if let picture = model.avatar.picture(roams: roams, talks: talks) {
            Image(uiImage: picture.frame(at: time))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// Twelve drawings a second (that's all the cat has), a few more for a GIF, and none when it has to be still.
private struct AvatarSchedule: TimelineSchedule {
    let isStill: Bool
    let perSecond: Double

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if isStill || mode == .lowFrequency { return AnySequence([date]) }
        let step = 1 / perSecond
        return AnySequence(sequence(first: date) { $0.addingTimeInterval(step) })
    }
}

/// The Coach button's picture. It stays in its place: the cat sways her tail, blinks, looks around, and smiles when
/// you change tabs. Your own picture or GIF plays in place too. Still when Umbra isn't on screen or motion is reduced.
struct SittingAvatar: View {
    /// Changing this makes the cat smile.
    var cue: String = ""
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// Where in her loop the cat smiles (see `sitting` in design/shadow-cat/make.py).
    private static let smileAt = 8.0

    private var isStill: Bool { reduceMotion || AppModel.isUITesting || phase != .active || model.coachOpen }

    var body: some View {
        TimelineView(AvatarSchedule(isStill: isStill, perSecond: model.avatar.isCustom ? 15 : 12)) { timeline in
            AvatarPicture(time: isStill ? 0 : max(0, timeline.date.timeIntervalSince(start)))
        }
        .onChange(of: cue) {
            if !model.avatar.isCustom { start = Date().addingTimeInterval(-Self.smileAt) }
        }
        .accessibilityHidden(true)
    }
}
