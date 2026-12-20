import SwiftUI
import ImageIO
import PhotosUI
import UmbraKit

/// The Coach's little character. Shows the picture you chose (a still image or an animated GIF),
/// or Umbra's own pixel shadow when you haven't chosen one. Moves with what the Coach is doing.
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
            ShadowSprite(blinking: blinks(t), mouthOpen: mood == .talking && sin(t * 14) > 0)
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

/// Umbra's own pixel character: a small round shadow with glowing eyes.
private struct ShadowSprite: View {
    let blinking: Bool
    let mouthOpen: Bool

    // 12 × 12 grid. B = body, D = dark edge, E = eye, M = mouth, . = empty
    private static let base = [
        "....DDDD....",
        "..DDBBBBDD..",
        ".DBBBBBBBBD.",
        ".DBBBBBBBBD.",
        "DBBEBBBBEBBD",
        "DBBEBBBBEBBD",
        "DBBBBBBBBBBD",
        "DBBBBBBBBBBD",
        ".DBBBBBBBBD.",
        ".DBBBBBBBBD.",
        "..DBDBBDBD..",
        "...D.DD.D..."
    ]

    var body: some View {
        Canvas { context, size in
            let cell = min(size.width, size.height) / 12
            for (row, line) in Self.base.enumerated() {
                for (column, character) in line.enumerated() {
                    var symbol = character
                    if symbol == "E", blinking { symbol = row == 5 ? "E" : "B" }
                    if row == 7, (5...6).contains(column), mouthOpen { symbol = "M" }
                    let color: Color?
                    switch symbol {
                    case "B": color = Color(red: 0.11, green: 0.10, blue: 0.16)
                    case "D": color = Color(red: 0.05, green: 0.05, blue: 0.08)
                    case "E": color = Theme.accent
                    case "M": color = Theme.accent.opacity(0.7)
                    default: color = nil
                    }
                    guard let color else { continue }
                    let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell + 0.5, height: cell + 0.5)
                    context.fill(Path(rect), with: .color(color))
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

    /// 10% bigger than the first version (34 pt).
    static let avatarSize: CGFloat = 37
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
                            SpeechBubble(text: line, pointsDown: pose.position.y > 70)
                                .fixedSize()
                                .position(bubblePosition(for: pose.position, in: geometry.size, above: pose.position.y > 70))
                                .transition(.opacity.combined(with: .scale(scale: 0.85)))
                        }
                    }
                }
                .animation(.easeOut(duration: 0.2), value: line)
            }
        }
        .allowsHitTesting(false)
    }

    /// Above the shadow (or below it near the top), kept inside the area.
    private func bubblePosition(for point: ShadowFlight.Point, in size: CGSize, above: Bool) -> CGPoint {
        let x = min(max(point.x, 90), max(90, size.width - 90))
        let gap = Self.avatarSize / 2 + 26
        let y = above ? point.y - gap : point.y + gap
        return CGPoint(x: x, y: y)
    }

    /// Makes the flight once per area size (the first layout, or rotation).
    private func currentFlight(for size: CGSize) -> ShadowFlight {
        if let flight, flight.width == Double(size.width), flight.height == Double(size.height) { return flight }
        let made = ShadowFlight(width: Double(size.width), height: Double(size.height), margin: 22,
                                logoCenter: .init(x: Double(logoCenter.x), y: Double(logoCenter.y)),
                                logoSize: Double(logoSize), seed: seed)
        DispatchQueue.main.async { flight = made }
        return made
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
