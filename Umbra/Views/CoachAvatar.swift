import SwiftUI
import ImageIO
import PhotosUI
import UmbraKit

/// The Coach's little character. Shows the picture you chose (a still image or an animated GIF),
/// or Umbra's own hooded shadow when you haven't chosen one. Moves with what the Coach is doing.
struct CoachAvatar: View {
    enum Mood { case idle, thinking, talking }

    @Environment(AppModel.self) private var model
    let mood: Mood
    var size: CGFloat = 44
    /// Off: a still picture (the floating bubble while the Coach is idle, to save battery).
    var animated = true

    var body: some View {
        // Pixel art doesn't need 120 fps: 20 fps when idle, 30 when busy. Saves battery.
        // Paused in UI tests, so the test runner sees a still screen.
        TimelineView(.animation(minimumInterval: mood == .idle ? 1.0 / 20 : 1.0 / 30,
                                paused: !animated || AppModel.isUITesting)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(glow(t)))
                    .blur(radius: size * 0.18)
                    .frame(width: size * 0.9, height: size * 0.9)
                picture(at: t)
                    .frame(width: size, height: size)
                    .scaleEffect(scale(t), anchor: .bottom)
                    .offset(y: bob(t))
            }
            .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func picture(at t: TimeInterval) -> some View {
        if let custom = model.avatar.animation {
            Image(uiImage: custom.frame(at: t))
                .interpolation(.none)
                .resizable()
                .scaledToFit()
        } else {
            ShadowSprite(blinking: blinks(t), mouthOpen: mood == .talking && sin(t * 14) > 0,
                         frame: animated && !AppModel.isUITesting ? [0, 1, 2, 1][Int(t * 4) % 4] : 0)
        }
    }

    // Motion: slow breathing when idle, a bob while thinking, a quick bounce while talking.
    private func bob(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle: return 0
        case .thinking: return CGFloat(sin(t * 3.2)) * size * 0.07
        case .talking: return -abs(CGFloat(sin(t * 9))) * size * 0.06
        }
    }

    private func scale(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle: return 1 + CGFloat(sin(t * 1.6)) * 0.025
        case .thinking: return 1
        case .talking: return 1 + abs(CGFloat(sin(t * 9))) * 0.04
        }
    }

    private func glow(_ t: TimeInterval) -> Double {
        switch mood {
        case .idle: return 0.12
        case .thinking: return 0.22 + 0.18 * sin(t * 2.4)
        case .talking: return 0.3
        }
    }

    private func blinks(_ t: TimeInterval) -> Bool {
        t.truncatingRemainder(dividingBy: 3.7) < 0.14
    }
}

/// Umbra's own pixel character: a hooded shadow with the app's blade as its horn, a crescent moon
/// on its chest, a ragged cloak that sways and little lights drifting around it.
private struct ShadowSprite: View {
    let blinking: Bool
    let mouthOpen: Bool
    /// Which cloak frame to draw (0, 1 or 2).
    var frame = 0

    private static let side = 28

    /// Three cloak frames, 28 × 28. Letters are colours (see `color`), dots are empty.
    private static let frames: [[String]] = [
        [
            ".....................R......",
            "....................IR......",
            "...................HIR......",
            "..................HLIR......",
            ".................HLIR.......",
            "...............HLLLIR.......",
            "...........OOMMMMMMR........",
            ".........OOMMMMMMMMR........",
            "........OLLMMMMMMMMO........",
            "...W...OLLMMMMMMMMMIO.......",
            "......OLLMKKKKKKKMDIO.......",
            "......OLMKKKKKKKKKDDIO......",
            "......OMKKKKKKKKKKKDIO..W...",
            "......OKKKKKKKKKKKKKIO......",
            ".....OMKKKKKKKKKKKKKIO......",
            ".....OMMKKKKKKKKKKKDIO......",
            "....OMMMKKKKKKKKKKKDDDOO....",
            "...OMMMMMMKKKKKKKDDDDDDIO...",
            "..OMMMMMMMMMDCCDDDDDDDDIO...",
            "...OOMMMMMMDCCDDDDDDDDIO....",
            ".....OMMDMDDCCDDDDDDDOO.....",
            "......OMDDOODCCDODDDO.O.....",
            ".......ODO..ODDO.ODDO.......",
            ".......OO...ODO...OO........",
            "........O....OO....O.....W..",
            ".............O..............",
            "............................",
            "............................"
        ],
        [
            ".....................R......",
            "....................IR......",
            "...................HIR......",
            "..................HLIR......",
            ".................HLIR.......",
            "...............HLLLIR.......",
            "...........OOMMMMMMR........",
            ".........OOMMMMMMMMR........",
            "........OLLMMMMMMMMO........",
            ".......OLLMMMMMMMMMIO.......",
            "...W..OLLMKKKKKKKMDIO.......",
            "......OLMKKKKKKKKKDDIO..W...",
            "......OMKKKKKKKKKKKDIO......",
            "......OKKKKKKKKKKKKKIO......",
            ".....OMKKKKKKKKKKKKKIO......",
            ".....OMMKKKKKKKKKKKDIO......",
            ".....OMMKKKKKKKKKKKDDDOOO...",
            "...OOMMMMMKKKKKKKDDDDDDIO...",
            "..OMMMMMMMMMDCCDDDDDDDDOO...",
            "...OOMMMMMMDCCDDDDDDDIO.....",
            ".....OMDMMDDCCDDDDDDODO.....",
            ".....OMDMOODDCCODDDO.OO.....",
            "......ODO..ODDO.ODDO........",
            "......ODO..ODO...OO......W..",
            ".......O....OO...OO.........",
            "............................",
            "............................",
            "............................"
        ],
        [
            ".....................R......",
            "....................IR......",
            "...................HIR......",
            "..................HLIR......",
            ".................HLIR.......",
            "...............HLLLIR.......",
            "...........OOMMMMMMR........",
            ".........OOMMMMMMMMR........",
            "........OLLMMMMMMMMO........",
            ".......OLLMMMMMMMMMIO.......",
            "......OLLMKKKKKKKMDIO...W...",
            "...W..OLMKKKKKKKKKDDIO......",
            "......OMKKKKKKKKKKKDIO......",
            "......OKKKKKKKKKKKKKIO......",
            ".....OMKKKKKKKKKKKKKIO......",
            ".....OMMKKKKKKKKKKKDIO......",
            "...OOMMMKKKKKKKKKKKDDIO.....",
            "..OMMMMMMMKKKKKKKDDDDDDOO...",
            "...OOMMMMMMMDCCDDDDDDDDIO...",
            ".....OMMMMMDCCDDDDDDDDDOO...",
            ".....ODMMODDCCDDDDDOODO.....",
            ".....ODMO.ODDCCDDDO..OO.....",
            "......OO..ODDO.ODDO......W..",
            "......OO..ODO...OO..........",
            "......O....OO...OO..........",
            ".................O..........",
            "............................",
            "............................"
        ]
    ]

    /// Left eye; the right one is its mirror image (x → 26 − x).
    private static let eye: [(x: Int, y: Int, color: Character)] = [
        (8, 11, "I"), (8, 12, "E"), (9, 12, "E"), (8, 13, "I"), (9, 13, "E"), (10, 13, "E"), (9, 14, "I"), (10, 14, "E"), (11, 14, "E")
    ]
    private static let closedEye: [(x: Int, y: Int, color: Character)] = [(8, 13, "I"), (9, 13, "I"), (10, 13, "I"), (11, 13, "I")]
    private static let mouth: [(x: Int, y: Int, color: Character)] = [(12, 16, "R"), (13, 16, "R"), (14, 16, "R"), (13, 17, "I")]

    private static func color(_ symbol: Character) -> Color? {
        switch symbol {
        case "O": return Color(hex: 0x05080F)   // outline
        case "D": return Color(hex: 0x141B32)   // cloak, dark side
        case "M": return Color(hex: 0x222E54)   // cloak
        case "L": return Color(hex: 0x3C528C)   // cloak, lit side
        case "H": return Color(hex: 0x688CCD)   // highlight
        case "K": return Color(hex: 0x04060C)   // inside the hood
        case "R", "W": return Theme.accent      // blade edge, drifting lights
        case "I": return Color(hex: 0x46BEF0)   // glow
        case "E": return Color(hex: 0xECFAFF)   // eyes
        case "C": return Color(hex: 0xD6F0FC)   // crescent
        default: return nil
        }
    }

    var body: some View {
        Canvas { context, size in
            var rows = Self.frames[min(max(frame, 0), Self.frames.count - 1)].map { Array($0) }
            for pixel in blinking ? Self.closedEye : Self.eye {
                rows[pixel.y][pixel.x] = pixel.color
                rows[pixel.y][26 - pixel.x] = pixel.color
            }
            if mouthOpen {
                for pixel in Self.mouth { rows[pixel.y][pixel.x] = pixel.color }
            }
            let cell = min(size.width, size.height) / CGFloat(Self.side)
            // Neighbours with the same colour are drawn as one bar: far fewer shapes per frame.
            for (y, row) in rows.enumerated() {
                var x = 0
                while x < row.count {
                    var end = x + 1
                    while end < row.count, row[end] == row[x] { end += 1 }
                    if let color = Self.color(row[x]) {
                        let rect = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell,
                                          width: CGFloat(end - x) * cell + 0.3, height: cell + 0.3)
                        context.fill(Path(rect), with: .color(color))
                    }
                    x = end
                }
            }
        }
    }
}

// MARK: - Your own picture

/// The picture you picked, as frames with timings (one frame for a still image).
struct AvatarAnimation {
    let frames: [UIImage]
    let delays: [Double]
    let total: Double

    init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = min(CGImageSourceGetCount(source), 240)
        var frames: [UIImage] = []
        var delays: [Double] = []
        for index in 0..<count {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            frames.append(UIImage(cgImage: image))
            let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
            let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            delays.append(delay < 0.02 ? 0.1 : delay)
        }
        guard !frames.isEmpty else { return nil }
        self.frames = frames
        self.delays = delays
        total = delays.reduce(0, +)
    }

    func frame(at time: TimeInterval) -> UIImage {
        guard frames.count > 1, total > 0 else { return frames[0] }
        var position = time.truncatingRemainder(dividingBy: total)
        for (index, delay) in delays.enumerated() {
            if position < delay { return frames[index] }
            position -= delay
        }
        return frames[frames.count - 1]
    }
}

/// Keeps the chosen picture on the phone.
@Observable
@MainActor
final class AvatarStore {
    private(set) var animation: AvatarAnimation?

    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("coach-avatar.data")
    }

    init() {
        if let data = try? Data(contentsOf: Self.file) { animation = AvatarAnimation(data: data) }
    }

    var isCustom: Bool { animation != nil }

    /// Saves a still image or GIF. Returns false when it isn't a picture.
    @discardableResult
    func set(_ data: Data) -> Bool {
        guard data.count < 20_000_000, let decoded = AvatarAnimation(data: data) else { return false }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: Self.file, options: .atomic)
        animation = decoded
        return true
    }

    func reset() {
        try? FileManager.default.removeItem(at: Self.file)
        animation = nil
    }
}

/// The Profile row to pick or remove the avatar.
struct AvatarSettingRow: View {
    @Environment(AppModel.self) private var model
    @State private var item: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        HStack(spacing: 14) {
            CoachAvatar(mood: .idle, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Coach avatar")
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.paper)
                Text(failed ? "That file isn't a picture." : (model.avatar.isCustom ? "Your picture" : "Umbra's shadow"))
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
            }
            Spacer()
            if model.avatar.isCustom {
                Button("Reset") { withAnimation(.snappy) { model.avatar.reset() } }
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.mist)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("avatarReset")
            }
            PhotosPicker(selection: $item, matching: .images) {
                Text("Choose")
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityIdentifier("avatarChoose")
        }
        .padding(.vertical, 10)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                let data = try? await picked.loadTransferable(type: Data.self)
                failed = !(data.map { model.avatar.set($0) } ?? false)
                item = nil
            }
        }
    }
}


/// Umbra's shadow flying around the logo on the Profile page: smooth curves, loops, spins and
/// now and then a dive straight through the U. Every so often it stops, floats on the spot and
/// says something in a little speech bubble. The path itself lives in `ShadowFlight` (tested).
/// It always stays inside this view, so it never slides under the header.
struct FloatingShadow: View {
    /// What this copy draws. The page uses two copies of the same flight: the shadow behind the
    /// logo (so it seems to pass through the U) and its speech bubble above it (so the U never
    /// cuts through the words).
    enum Layer { case shadow, bubble }

    /// Where the U's hollow middle is, in this view's space.
    let logoCenter: CGPoint
    let logoSize: CGFloat
    /// What it says while it hovers, in turn.
    var lines: [String] = []
    var layer: Layer = .shadow
    /// Both layers share the seed and start time, so they follow exactly the same path.
    var seed: UInt64 = 1
    var started: Date = Date()

    /// Big enough to see the horn, the eyes and the cloak.
    static let avatarSize: CGFloat = 48
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight: ShadowFlight?

    var body: some View {
        GeometryReader { geometry in
            // 60 frames a second only while the Profile page is open. Still in UI tests.
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || AppModel.isUITesting)) { context in
                let pose = currentFlight(for: geometry.size).pose(at: max(0, context.date.timeIntervalSince(started)))
                let line = pose.hoverNumber.flatMap { lines.isEmpty ? nil : lines[$0 % lines.count] }
                ZStack {
                    switch layer {
                    case .shadow:
                        CoachAvatar(mood: line == nil ? .idle : .talking, size: Self.avatarSize, animated: !AppModel.isUITesting)
                            .scaleEffect(x: pose.facingLeft ? -pose.scale : pose.scale, y: pose.scale)
                            .rotationEffect(.degrees(pose.angle))
                            .animation(.easeInOut(duration: 0.25), value: pose.facingLeft)
                            .position(x: pose.position.x, y: pose.position.y)
                    case .bubble:
                        if let line {
                            let above = pose.position.y > Self.roomAbove
                            BubblePlacement(point: CGPoint(x: pose.position.x, y: pose.position.y), above: above,
                                            gap: Self.avatarSize / 2 + 6) {
                                SpeechBubble(text: line, pointsDown: above)
                            }
                            .transition(.opacity)
                        }
                    }
                }
                .animation(.easeOut(duration: 0.2), value: line)
            }
        }
        .allowsHitTesting(false)
    }

    /// Below this height there's no room for a bubble of three lines above the shadow, so it goes under it.
    static let roomAbove: Double = 110

    /// Makes the flight once per area size (the first layout, or rotation).
    private func currentFlight(for size: CGSize) -> ShadowFlight {
        if let flight, flight.width == Double(size.width), flight.height == Double(size.height) { return flight }
        let made = ShadowFlight(width: Double(size.width), height: Double(size.height), margin: 26,
                                logoCenter: .init(x: Double(logoCenter.x), y: Double(logoCenter.y)),
                                logoSize: Double(logoSize), seed: seed)
        DispatchQueue.main.async { flight = made }
        return made
    }
}


/// Puts the speech bubble above or below the shadow, using the bubble's real size: long lines wrap,
/// and the bubble always stays inside the page.
private struct BubblePlacement: Layout {
    let point: CGPoint
    let above: Bool
    let gap: CGFloat

    static let widest: CGFloat = 230

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let bubble = subviews.first else { return }
        let offer = ProposedViewSize(width: min(Self.widest, bounds.width), height: nil)
        let size = bubble.sizeThatFits(offer)
        let x = min(max(point.x - size.width / 2, 0), max(0, bounds.width - size.width))
        let y = above ? point.y - gap - size.height : point.y + gap
        bubble.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + max(0, y)), anchor: .topLeading, proposal: offer)
    }
}

/// A small rounded bubble with a little tail, for the shadow's lines.
private struct SpeechBubble: View {
    let text: String
    /// Tail pointing down (bubble above the shadow) or up (bubble below it).
    let pointsDown: Bool

    var body: some View {
        VStack(spacing: -1) {
            if !pointsDown { tail.rotationEffect(.degrees(180)) }
            Text(text)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Theme.paper)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Theme.hairline, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
            if pointsDown { tail }
        }
    }

    private var tail: some View {
        Triangle()
            .fill(Theme.cardRaised)
            .frame(width: 12, height: 7)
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
