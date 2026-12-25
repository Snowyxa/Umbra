import SwiftUI
import UmbraKit

/// The Coach's little character: the animal you picked in Appearance. Moves with what the Coach is doing.
struct CoachAvatar: View {
    enum Mood { case idle, thinking, talking }

    let mood: Mood
    var size: CGFloat = 44
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Also in UI tests, so the test runner sees a still screen.
    private var isStill: Bool { !animated || reduceMotion || AppModel.isUITesting }

    var body: some View {
        // A small creature doesn't need 120 fps: 20 fps when idle, 30 when busy. Saves battery.
        TimelineView(.animation(minimumInterval: mood == .idle ? 1.0 / 20 : 1.0 / 30,
                                paused: isStill)) { timeline in
            let t = isStill ? 0 : timeline.date.timeIntervalSinceReferenceDate
            AvatarPicture(time: t, talks: mood == .talking)
                .frame(width: size, height: size)
                .scaleEffect(scale(t), anchor: .bottom)
                .offset(y: bob(t))
        }
        .accessibilityHidden(true)
    }

    // Motion: slow breathing when idle, a bob while thinking. Talking has its own drawings.
    private func bob(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle, .talking: return 0
        case .thinking: return CGFloat(sin(t * 3.2)) * size * 0.07
        }
    }

    private func scale(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle: return 1 + CGFloat(sin(t * 1.6)) * 0.025
        case .thinking, .talking: return 1
        }
    }
}

// MARK: - The drawings

/// Drawings that play one after another.
struct AvatarAnimation {
    let frames: [UIImage]
    let perSecond: Double

    /// Every drawing on one sheet of square cells: unpacked once, so showing a frame costs almost nothing.
    init?(sheet: UIImage?, cell: Int, perSecond: Double) {
        guard let packed = sheet?.cgImage,
              let canvas = CGContext(data: nil, width: packed.width, height: packed.height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        canvas.draw(packed, in: CGRect(x: 0, y: 0, width: packed.width, height: packed.height))
        guard let whole = canvas.makeImage() else { return nil }
        let columns = whole.width / cell
        let frames = (0..<(columns * (whole.height / cell))).compactMap { index in
            whole.cropping(to: CGRect(x: index % columns * cell, y: index / columns * cell, width: cell, height: cell))
                .map { UIImage(cgImage: $0) }
        }
        guard !frames.isEmpty else { return nil }
        self.init(frames: frames, perSecond: perSecond)
    }

    private init(frames: [UIImage], perSecond: Double) {
        self.frames = frames
        self.perSecond = perSecond
    }

    /// Some of the drawings as an animation of their own.
    func part(_ range: Range<Int>) -> AvatarAnimation? {
        guard range.upperBound <= frames.count else { return nil }
        return AvatarAnimation(frames: Array(frames[range]), perSecond: perSecond)
    }

    func frame(at time: TimeInterval) -> UIImage {
        // The tiny extra keeps a time that lies exactly on a drawing from rounding down to the one before.
        frames[Int((max(0, time) * perSecond + 0.001).rounded(.down)) % frames.count]
    }
}

/// The sheets of every animal (drawn by design/companions/make.py), read the first time they're needed.
@MainActor
extension CoachAnimal {
    private static var kept: [String: AvatarAnimation] = [:]

    private func drawings(_ sheet: Sheet, cell: Int, perSecond: Double, part: Range<Int>? = nil) -> AvatarAnimation? {
        let key = "\(file(sheet)) \(part?.lowerBound ?? 0)"
        if let known = Self.kept[key] { return known }
        let all = AvatarAnimation(sheet: UIImage(named: file(sheet)), cell: cell, perSecond: perSecond)
        let made = part.map { all?.part($0) } ?? all
        Self.kept[key] = made
        return made
    }

    func picture(talks: Bool = false) -> AvatarAnimation? {
        drawings(talks ? .talking : .sitting, cell: 36, perSecond: 12)
    }

    /// Flying on the Profile page: 12 drawings of gliding, 24 of talking in the air, 12 rolled up for a flip.
    func flying(_ move: CatFlight.Move) -> AvatarAnimation? {
        let part: Range<Int>
        switch move {
        case .glide: part = 0..<12
        case .hover: part = 12..<36
        case .flip: part = 36..<48
        }
        return drawings(.flying, cell: 48, perSecond: 12, part: part)
    }

    /// On the Sleep Planner: 24 drawings of sitting up with heavy eyes, 24 of a nap, 24 tucked in bed.
    func resting(_ rest: SleepPlanState.Rest) -> AvatarAnimation? {
        let part: Range<Int>
        switch rest {
        case .short: part = 0..<24
        case .good: part = 24..<48
        case .full: part = 48..<72
        }
        return drawings(.resting, cell: 48, perSecond: 6, part: part)
    }
}

/// Settings grid of the Coach's animals. Tapping one changes it everywhere in Umbra.
struct CoachAnimalPicker: View {
    @Environment(AppModel.self) private var model

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(CoachAnimal.allCases) { animal in
                let isSelected = model.settings.coachAnimal == animal
                Button { withAnimation(.snappy) { model.settings.coachAnimal = animal } } label: {
                    VStack(spacing: 10) {
                        SittingAvatar(animal: animal)
                            // 2 points for every pixel. The empty rows above the ears may stick out.
                            .frame(width: 72, height: 72)
                            .offset(y: -3)
                            .frame(maxWidth: .infinity)
                            .frame(height: 78)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 19, style: .continuous)
                                    .stroke(isSelected ? Theme.accent : .clear, lineWidth: 2)
                                    .padding(-4)
                            )
                        Text(animal.title)
                            .font(.umbraWide(11, .semibold))
                            .foregroundStyle(isSelected ? Theme.paper : Theme.mist)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(animal.spokenName)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("animal-\(animal.rawValue)")
            }
        }
        .padding(.vertical, 12)
    }
}

/// The Coach's animal on the Profile page: it flies around the logo, does flips, and stops beside it to say a word.
/// The path lives in `CatFlight` (tested). The words get the room between the logo and the edge of the page,
/// so they never cover the logo.
struct FlyingAnimal: View {
    /// Free space above and below the logo and its name, for it to fly through.
    static let room: CGFloat = 54
    /// The logo with its name, and a little air.
    static let logoWidth: CGFloat = 140

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight: CatFlight?
    @State private var seed = UInt64.random(in: 0...UInt64.max)
    @State private var started = Date()
    /// What it says, one at each stop. Hello first, then in any order.
    @State private var words: [String] = []

    var body: some View {
        GeometryReader { geometry in
            // 60 frames a second only while you can see it: not when the page is scrolled down. Still in UI tests.
            let isScrolledAway = geometry.frame(in: .global).maxY <= 0
            TimelineView(.animation(minimumInterval: PowerSaver.interval(perSecond: 60), paused: isStill || isScrolledAway)) { context in
                let time = isStill ? 0 : max(0, context.date.timeIntervalSince(started))
                let pose = currentFlight(for: geometry.size).pose(at: time)
                ZStack {
                    if let picture = model.settings.coachAnimal.flying(pose.move) {
                        Image(uiImage: picture.frame(at: time))
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: size, height: size)
                            // Never exactly 0 wide: that can't be drawn.
                            .scaleEffect(x: abs(pose.turn) < 0.05 ? 0.05 : pose.move == .hover ? abs(pose.turn) : pose.turn)
                            .rotationEffect(.degrees(pose.angle))
                            .position(x: pose.position.x, y: pose.position.y)
                    }
                    if pose.move == .hover, !words.isEmpty {
                        BesideLogo(point: CGPoint(x: pose.position.x, y: pose.position.y - size / 2 + 2), logoWidth: Self.logoWidth) {
                            SpeechBubble(text: words[pose.stops % words.count])
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: pose.move == .hover)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: model.settings.coachAnimal, initial: true) { _, animal in
            words = ["Hi!"] + animal.words.shuffled()
        }
    }

    private var isStill: Bool { reduceMotion || AppModel.isUITesting }
    /// The drawings have room around them for the tail.
    private let size: CGFloat = 64

    /// Makes the flight once per area size (the first layout, or rotation).
    private func currentFlight(for size: CGSize) -> CatFlight {
        if let flight, flight.width == Double(size.width), flight.height == Double(size.height) { return flight }
        let made = CatFlight(width: Double(size.width), height: Double(size.height), logoWidth: Double(Self.logoWidth),
                             logoHeight: Double(size.height - 2 * Self.room), seed: seed)
        DispatchQueue.main.async { flight = made }
        return made
    }
}

/// Puts the bubble above the animal, between the logo and the edge of the page.
private struct BesideLogo: Layout {
    /// Where the bubble's tail points.
    let point: CGPoint
    let logoWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bubble = subviews.first else { return }
        let side = max(0, (bounds.width - logoWidth) / 2)
        let size = bubble.sizeThatFits(.unspecified)
        let isLeft = point.x < bounds.width / 2
        let lowest = isLeft ? 0 : bounds.width - side
        let highest = max(lowest, lowest + side - size.width)
        let x = min(max(point.x - size.width / 2, lowest), highest)
        bubble.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + max(0, point.y - size.height)), anchor: .topLeading, proposal: .unspecified)
    }
}

/// A small rounded bubble with a little tail.
private struct SpeechBubble: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.umbraWide(13, .semibold))
                .foregroundStyle(Theme.paper)
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Theme.cardRaised, in: Capsule())
            Triangle()
                .fill(Theme.cardRaised)
                .frame(width: 10, height: 6)
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
