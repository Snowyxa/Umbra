import SwiftUI

/// The Coach's look: the picture you chose (a still image or a GIF), or Umbra's own cat.
struct AvatarPicture: View {
    /// Which moment of the animation to show. 0 = the cat sits and looks at you.
    var time: TimeInterval = 0
    /// The cat that sneaks around and dives into her shadow, instead of the one that sits still.
    var roams = false
    @Environment(AppModel.self) private var model

    var body: some View {
        if let picture = model.avatar.picture(roams: roams) {
            Image(uiImage: picture.frame(at: time))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// A few drawings a second, and none when it has to be still.
private struct AvatarSchedule: TimelineSchedule {
    let isStill: Bool
    let perSecond: Double

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if isStill || mode == .lowFrequency { return AnySequence([date]) }
        let step = 1 / perSecond
        return AnySequence(sequence(first: date) { $0.addingTimeInterval(step) })
    }
}

/// Your own picture or GIF on the Coach button. Still when Umbra isn't on screen or motion is reduced.
struct OwnAvatar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private var isStill: Bool { reduceMotion || AppModel.isUITesting || phase != .active || model.coachOpen }

    var body: some View {
        TimelineView(AvatarSchedule(isStill: isStill, perSecond: 15)) { timeline in
            AvatarPicture(time: isStill ? 0 : max(0, timeline.date.timeIntervalSince(start)))
        }
        .accessibilityHidden(true)
    }
}
