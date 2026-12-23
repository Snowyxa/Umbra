import SwiftUI

/// Umbra's ghost in pixel art, in the look you chose (see `GhostStyle`).
struct UmbraGhost: View {
    /// Shows this one instead of your choice (for the picker).
    var style: GhostStyle?
    /// 1 = eyes open, 0 = closed.
    var eyes: Double = 1
    /// Below 0 looks left, above 0 looks right. Pixels move one step at a time.
    var look: Double = 0
    var mouthOpen = false
    /// Goes through the flying frames as it grows.
    var sway: Double = 0
    /// 0 to 1 during a flip. The flyer has its own drawings for it, the others turn in steps of 30°.
    var flip: Double?
    @AppStorage(GhostStyle.key) private var chosen = GhostStyle.flyer

    var body: some View {
        let ghost = style ?? chosen
        let rows = ghost.rows(ghost.frame(eyesOpen: eyes > 0.5, talking: mouthOpen, look: look, sway: sway, flip: flip))
        Canvas { context, size in
            let grid = CGFloat(max(1, rows.count))
            let cell = min(size.width, size.height) / grid
            let left = (size.width - cell * grid) / 2
            let top = (size.height - cell * grid) / 2
            // Neighbours with the same colour are drawn as one bar: far fewer shapes per frame.
            for (y, row) in rows.enumerated() {
                var x = 0
                while x < row.count {
                    var end = x + 1
                    while end < row.count, row[end] == row[x] { end += 1 }
                    if let color = GhostStyle.color(row[x]) {
                        // A hair of overlap, so no thin lines show between the pixels.
                        let bar = CGRect(x: left + CGFloat(x) * cell, y: top + CGFloat(y) * cell,
                                         width: CGFloat(end - x) * cell + 0.3, height: cell + 0.3)
                        context.fill(Path(bar), with: .color(color))
                    }
                    x = end
                }
            }
        }
        .rotationEffect(.degrees(ghost == .flyer ? 0 : -30 * ((flip ?? 0) * 12).rounded(.down)))
        .accessibilityHidden(true)
    }
}

/// Tap a ghost to make it yours.
struct GhostPicker: View {
    @Environment(AppModel.self) private var model
    @AppStorage(GhostStyle.key) private var chosen = GhostStyle.flyer

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 14) {
            ForEach(GhostStyle.allCases) { style in
                let on = style == chosen && !model.avatar.isCustom
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) {
                        model.avatar.reset()
                        chosen = style
                    }
                } label: {
                    VStack(spacing: 6) {
                        UmbraGhost(style: style)
                            .frame(width: 54, height: 54)
                            .scaleEffect(on ? 1.12 : 1)
                            .opacity(on ? 1 : 0.6)
                        Text(style.title)
                            .font(.umbraWide(11, .semibold))
                            .foregroundStyle(on ? Theme.paper : Theme.mist)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("ghost-\(style.rawValue)")
            }
        }
        .padding(.vertical, 8)
    }
}

/// Where the bubble's creature is and what it does: hover, fly to one side, turn, fly back, flip, blink. Repeats every 12 seconds.
struct GhostMoves: Equatable {
    static let cycle = 12.0
    static let flipTime = 0.9

    /// Shares of its own size.
    var x = 0.0
    var y = 0.0
    var facesLeft = false
    var flip: Double?
    var eyesOpen = true

    static func at(_ time: Double) -> GhostMoves {
        let t = time.truncatingRemainder(dividingBy: cycle)
        var move = GhostMoves()
        move.y = 0.035 * sin(t * 2.6)
        switch t {
        case 2..<3.2: move.x = ease(0, -1, (t - 2) / 1.2); move.facesLeft = true
        case 3.2..<5.4: move.x = ease(-1, 1, (t - 3.2) / 2.2)
        case 5.4..<6.6: move.x = ease(1, 0, (t - 5.4) / 1.2); move.facesLeft = true
        case 8..<(8 + flipTime): move.startFlip((t - 8) / flipTime)
        case 0.8..<0.95, 6.9..<7.05, 10.6..<10.75: move.eyesOpen = false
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
        return (2..<6.6).contains(t) || (7.9..<9).contains(t) ? 1.0 / 24 : 1.0 / 8
    }

    private static func ease(_ from: Double, _ to: Double, _ share: Double) -> Double {
        from + (to - from) * share * share * (3 - 2 * share)
    }
}

/// Redraws 24 times a second while the creature moves, 8 while it hovers, and never when it has to be still.
private struct GhostSchedule: TimelineSchedule {
    let start: Date
    let isStill: Bool
    /// A flip you caused, for smooth frames there too.
    let flipAt: Date

    func entries(from date: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if isStill || mode == .lowFrequency { return AnySequence([date]) }
        return AnySequence(sequence(first: date) { last in
            let flipping = (0..<GhostMoves.flipTime).contains(last.timeIntervalSince(flipAt))
            return last.addingTimeInterval(flipping ? 1.0 / 24 : GhostMoves.pause(at: max(0, last.timeIntervalSince(start))))
        })
    }
}

/// The creature living in the Coach bubble: Umbra's, or the picture you chose. It flies side to side, does a flip now
/// and then, and flips when you change tabs. It stops when Umbra isn't on screen or motion is reduced.
struct FlyingAvatar: View {
    let size: CGFloat
    /// Changing this makes it flip.
    var cue: String = ""
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var flipAt = Date.distantPast

    private var isStill: Bool { reduceMotion || AppModel.isUITesting || phase != .active || model.coachOpen }

    var body: some View {
        TimelineView(GhostSchedule(start: start, isStill: isStill, flipAt: flipAt)) { timeline in
            let time = max(0, timeline.date.timeIntervalSince(start))
            let move = isStill ? GhostMoves() : self.move(at: timeline.date, time)
            picture(move, time: time, date: timeline.date)
                .frame(width: size, height: size)
                .offset(x: move.x * size, y: move.y * size)
        }
        .onChange(of: cue) { flipAt = Date() }
        .accessibilityHidden(true)
    }

    private func move(at date: Date, _ time: Double) -> GhostMoves {
        var move = GhostMoves.at(time)
        let since = date.timeIntervalSince(flipAt)
        if move.flip == nil, since >= 0, since < GhostMoves.flipTime { move.startFlip(since / GhostMoves.flipTime) }
        return move
    }

    @ViewBuilder
    private func picture(_ move: GhostMoves, time: Double, date: Date) -> some View {
        if let custom = model.avatar.animation {
            Image(uiImage: custom.frame(at: isStill ? 0 : date.timeIntervalSinceReferenceDate))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(-360 * (move.flip ?? 0)))
        } else {
            UmbraGhost(eyes: move.eyesOpen ? 1 : 0, sway: isStill ? 0 : time * 8, flip: move.flip)
                .scaleEffect(x: move.facesLeft ? -1 : 1)
        }
    }
}
