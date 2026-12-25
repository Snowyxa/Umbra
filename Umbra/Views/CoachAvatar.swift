import SwiftUI
import ImageIO
import PhotosUI
import UmbraKit

/// The Coach's little character. Shows the picture you chose (a still image or an animated GIF),
/// or Umbra's light blue cat when you haven't chosen one. Moves with what the Coach is doing.
struct CoachAvatar: View {
    enum Mood { case idle, thinking, talking }

    let mood: Mood
    var size: CGFloat = 44
    var animated = true
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Also in UI tests, so the test runner sees a still screen.
    private var isStill: Bool { !animated || reduceMotion || AppModel.isUITesting }

    var body: some View {
        // A small creature doesn't need 120 fps: 20 fps when idle, 30 when busy. Saves battery.
        TimelineView(.animation(minimumInterval: mood == .idle ? 1.0 / 20 : 1.0 / 30,
                                paused: isStill)) { timeline in
            let t = isStill ? 0 : timeline.date.timeIntervalSinceReferenceDate
            AvatarPicture(time: t, talks: catTalks)
                .frame(width: size, height: size)
                .scaleEffect(scale(t), anchor: .bottom)
                .offset(y: bob(t))
        }
        .accessibilityHidden(true)
    }

    /// The cat has her own talking drawings. Your own picture bounces instead.
    private var catTalks: Bool { mood == .talking && !model.avatar.isCustom }

    // Motion: slow breathing when idle, a bob while thinking, a quick bounce while talking.
    private func bob(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle: return 0
        case .thinking: return CGFloat(sin(t * 3.2)) * size * 0.07
        case .talking: return catTalks ? 0 : -abs(CGFloat(sin(t * 9))) * size * 0.06
        }
    }

    private func scale(_ t: TimeInterval) -> CGFloat {
        switch mood {
        case .idle: return 1 + CGFloat(sin(t * 1.6)) * 0.025
        case .thinking: return 1
        case .talking: return catTalks ? 1 : 1 + abs(CGFloat(sin(t * 9))) * 0.04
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
        // A photo takes 48 MB unpacked and can lie on its side: once small and upright is enough.
        let small: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                      kCGImageSourceCreateThumbnailWithTransform: true,
                                      kCGImageSourceThumbnailMaxPixelSize: 300]
        var frames: [UIImage] = []
        var delays: [Double] = []
        for index in 0..<count {
            let photo = count == 1 ? CGImageSourceCreateThumbnailAtIndex(source, index, small as CFDictionary) : nil
            guard let image = photo ?? CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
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

    /// Every drawing on one sheet of square cells: unpacked once, so showing a frame costs almost nothing.
    init?(sheet: UIImage?, cell: Int, perSecond: Double) {
        guard let packed = sheet?.cgImage,
              let canvas = CGContext(data: nil, width: packed.width, height: packed.height, bitsPerComponent: 8, bytesPerRow: 0,
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        canvas.draw(packed, in: CGRect(x: 0, y: 0, width: packed.width, height: packed.height))
        guard let whole = canvas.makeImage() else { return nil }
        let columns = whole.width / cell
        frames = (0..<(columns * (whole.height / cell))).compactMap { index in
            whole.cropping(to: CGRect(x: index % columns * cell, y: index / columns * cell, width: cell, height: cell))
                .map { UIImage(cgImage: $0) }
        }
        guard !frames.isEmpty else { return nil }
        delays = Array(repeating: 1 / perSecond, count: frames.count)
        total = Double(frames.count) / perSecond
    }

    private init(frames: [UIImage], delays: [Double]) {
        self.frames = frames
        self.delays = delays
        total = delays.reduce(0, +)
    }

    /// Some of the drawings as an animation of their own.
    func part(_ range: Range<Int>) -> AvatarAnimation? {
        guard range.upperBound <= frames.count else { return nil }
        return AvatarAnimation(frames: Array(frames[range]), delays: Array(delays[range]))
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
    /// Your own picture, when you chose one.
    private(set) var animation: AvatarAnimation?
    /// What to show: yours, or Umbra's cat (her sheets are drawn by design/shadow-cat/make.py).
    func picture(talks: Bool = false) -> AvatarAnimation? {
        animation ?? (talks ? Self.talkingCat : nil) ?? Self.sittingCat
    }

    /// The same, flying on the Profile page.
    func flying(_ move: CatFlight.Move) -> AvatarAnimation? {
        if let animation { return animation }
        switch move {
        case .glide: return Self.glidingCat
        case .hover: return Self.hoveringCat
        case .flip: return Self.flippingCat
        }
    }

    /// The same, on the Sleep Planner.
    func resting(_ rest: SleepPlanState.Rest) -> AvatarAnimation? {
        if let animation { return animation }
        switch rest {
        case .short: return Self.sleepyCat
        case .good: return Self.nappingCat
        case .full: return Self.sleepingCat
        }
    }

    // One sheet: 24 drawings of sitting up with heavy eyes, 24 of a nap, 24 fast asleep.
    private static let restingCat = AvatarAnimation(sheet: UIImage(named: "SleepingCat.png"), cell: 48, perSecond: 6)
    private static let sleepyCat = restingCat?.part(0..<24)
    private static let nappingCat = restingCat?.part(24..<48)
    private static let sleepingCat = restingCat?.part(48..<72)

    // One sheet: 12 drawings of gliding, 24 of talking in the air, 12 rolled up for a flip.
    private static let flyingCat = AvatarAnimation(sheet: UIImage(named: "FlyingCat.png"), cell: 48, perSecond: 12)
    private static let glidingCat = flyingCat?.part(0..<12)
    private static let hoveringCat = flyingCat?.part(12..<36)
    private static let flippingCat = flyingCat?.part(36..<48)
    private static let sittingCat = AvatarAnimation(sheet: UIImage(named: "SittingCat.png"), cell: 36, perSecond: 12)
    private static let talkingCat = AvatarAnimation(sheet: UIImage(named: "TalkingCat.png"), cell: 36, perSecond: 12)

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
                Text(failed ? "That file isn't a picture." : (model.avatar.isCustom ? "Your picture" : "Umbra's cat. Or choose your own picture or GIF"))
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


/// Umbra's cat on the Profile page: she flies around the logo, does flips, and stops beside it to say a word.
/// The path lives in `CatFlight` (tested). Her words get the room between the logo and the edge of the page,
/// so they never cover the logo.
struct FlyingCat: View {
    /// Free space above and below the logo and its name, for her to fly through.
    static let room: CGFloat = 54
    /// The logo with its name, and a little air.
    static let logoWidth: CGFloat = 140

    /// What she says, one at each stop.
    let words: [String]
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flight: CatFlight?
    @State private var seed = UInt64.random(in: 0...UInt64.max)
    @State private var started = Date()

    var body: some View {
        GeometryReader { geometry in
            // 60 frames a second only while you can see her: not when the page is scrolled down. Still in UI tests.
            let isScrolledAway = geometry.frame(in: .global).maxY <= 0
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: isStill || isScrolledAway)) { context in
                let time = isStill ? 0 : max(0, context.date.timeIntervalSince(started))
                let pose = currentFlight(for: geometry.size).pose(at: time)
                ZStack {
                    if let picture = model.avatar.flying(pose.move) {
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
    }

    private var isStill: Bool { reduceMotion || AppModel.isUITesting }
    /// The flying cat's drawings have room around them for her tail; your own picture fills its square.
    private var size: CGFloat { model.avatar.isCustom ? 46 : 64 }

    /// Makes the flight once per area size (the first layout, or rotation).
    private func currentFlight(for size: CGSize) -> CatFlight {
        if let flight, flight.width == Double(size.width), flight.height == Double(size.height) { return flight }
        let made = CatFlight(width: Double(size.width), height: Double(size.height), logoWidth: Double(Self.logoWidth),
                             logoHeight: Double(size.height - 2 * Self.room), seed: seed)
        DispatchQueue.main.async { flight = made }
        return made
    }
}

/// Puts the bubble above the cat, between the logo and the edge of the page.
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
