import SwiftUI

/// The Coach's look: the picture you chose (a still image or a GIF), or Umbra's own shadow cat.
struct AvatarPicture: View {
    /// Which moment of the animation to show. 0 = the cat sits and looks at you.
    var time: TimeInterval = 0
    @Environment(AppModel.self) private var model

    var body: some View {
        if let picture = model.avatar.picture {
            Image(uiImage: picture.frame(at: time))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityHidden(true)
        }
    }
}

/// Where the bubble's picture is and what it does: hover, fly to one side, fly back, flip. Repeats every 12 seconds.
struct AvatarMoves: Equatable {
    static let cycle = 12.0
    static let flipTime = 0.9

    /// Shares of its own size.
    var x = 0.0
    var y = 0.0
    var flip: Double?

    static func at(_ time: Double) -> AvatarMoves {
        let t = time.truncatingRemainder(dividingBy: cycle)
        var move = AvatarMoves()
        move.y = 0.035 * sin(t * 2.6)
        switch t {
        case 2..<3.2: move.x = ease(0, -1, (t - 2) / 1.2)
        case 3.2..<5.4: move.x = ease(-1, 1, (t - 3.2) / 2.2)
        case 5.4..<6.6: move.x = ease(1, 0, (t - 5.4) / 1.2)
        case 8..<(8 + flipTime): move.startFlip((t - 8) / flipTime)
        default: break
        }
        move.x *= 0.16
        return move
    }

    mutating func startFlip(_ progress: Double) {
        flip = progress
        y -= sin(progress * .pi) * 0.28
    }

    /// Moving needs smooth steps; hovering doesn't. That keeps it cheap.
    static func pause(at time: Double) -> Double {
        let t = time.truncatingRemainder(dividingBy: cycle)
        return (2..<6.6).contains(t) || (7.9..<9).contains(t) ? 1.0 / 24 : 1.0 / 15
    }

    private static func ease(_ from: Double, _ to: Double, _ share: Double) -> Double {
        from + (to - from) * share * share * (3 - 2 * share)
    }
}

/// Redraws 24 times a second while the picture moves, 15 while it hovers (GIFs need that), and never when it has to be still.
private struct AvatarSchedule: TimelineSchedule {
    let start: Date
    let isStill: Bool
    /// A flip you caused, for smooth frames there too.
    let flipAt: Date
    /// The cat has 12 drawings a second, so more would be wasted battery.
    let isCat: Bool

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if isStill || mode == .lowFrequency { return AnySequence([date]) }
        if isCat { return AnySequence(sequence(first: date) { $0.addingTimeInterval(1.0 / 12) }) }
        return AnySequence(sequence(first: date) { last in
            let flipping = (0..<AvatarMoves.flipTime).contains(last.timeIntervalSince(flipAt))
            return last.addingTimeInterval(flipping ? 1.0 / 24 : AvatarMoves.pause(at: max(0, last.timeIntervalSince(start))))
        })
    }
}

/// Lives in the Coach bubble. The shadow cat sinks into its own shadow, sneaks along and pops up again, also when
/// you change tabs. Your own picture flies side to side and flips instead. It stops when Umbra isn't on screen or motion is reduced.
struct FlyingAvatar: View {
    let size: CGFloat
    /// Changing this makes it dive or flip.
    var cue: String = ""
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var flipAt = Date.distantPast

    private var isCat: Bool { !model.avatar.isCustom }
    private var isStill: Bool { reduceMotion || AppModel.isUITesting || phase != .active || model.coachOpen }

    var body: some View {
        TimelineView(AvatarSchedule(start: start, isStill: isStill, flipAt: flipAt, isCat: isCat)) { timeline in
            let time = max(0, timeline.date.timeIntervalSince(start))
            let move = isStill || isCat ? AvatarMoves() : self.move(at: timeline.date, time)
            AvatarPicture(time: isStill ? 0 : time)
                .rotationEffect(.degrees(-360 * (move.flip ?? 0)))
                // A little smaller for the cat, so its shadow stays inside the round bubble.
                .frame(width: isCat ? size * 0.82 : size, height: isCat ? size * 0.82 : size)
                .frame(width: size, height: size)
                .offset(x: move.x * size, y: move.y * size)
        }
        .onChange(of: cue) {
            // The cat's loop dives 3 seconds in.
            if isCat { start = Date().addingTimeInterval(-3) } else { flipAt = Date() }
        }
        .accessibilityHidden(true)
    }

    private func move(at date: Date, _ time: Double) -> AvatarMoves {
        var move = AvatarMoves.at(time)
        let since = date.timeIntervalSince(flipAt)
        if move.flip == nil, since >= 0, since < AvatarMoves.flipTime { move.startFlip(since / AvatarMoves.flipTime) }
        return move
    }
}
