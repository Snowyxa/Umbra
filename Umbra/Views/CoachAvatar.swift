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

    var body: some View {
        // Pixel art doesn't need 120 fps: 20 fps when idle, 30 when busy. Saves battery.
        TimelineView(.animation(minimumInterval: mood == .idle ? 1.0 / 20 : 1.0 / 30)) { timeline in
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


/// Umbra's shadow drifting around the logo on the Profile page. Now and then it floats
/// straight through the middle of the U, at random moments, never in a fixed loop.
struct FloatingShadow: View {
    /// Where the U's hollow middle is, in this view's space.
    let logoCenter: CGPoint
    let logoSize: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: CGPoint?
    @State private var tilt: Double = 0

    var body: some View {
        GeometryReader { geometry in
            CoachAvatar(mood: .idle, size: 34)
                .rotationEffect(.degrees(tilt))
                .position(position ?? start(in: geometry.size))
                .task(id: geometry.size) {
                    guard !reduceMotion, geometry.size.width > 0 else { return }
                    await wander(in: geometry.size)
                }
        }
        .allowsHitTesting(false)
    }

    private func start(in size: CGSize) -> CGPoint {
        CGPoint(x: logoCenter.x - logoSize * 0.9, y: logoCenter.y - logoSize * 0.35)
    }

    private func wander(in size: CGSize) async {
        if position == nil { position = start(in: size) }
        while !Task.isCancelled {
            if Double.random(in: 0...1) < 0.3 {
                // Through the U: in from above, down through the middle, out below.
                let above = CGPoint(x: logoCenter.x + .random(in: -6...6), y: logoCenter.y - logoSize * 0.75)
                let below = CGPoint(x: logoCenter.x + .random(in: -6...6), y: logoCenter.y + logoSize * 0.8)
                let (from, to) = Bool.random() ? (above, below) : (below, above)
                await glide(to: from, seconds: .random(in: 2.2...3.4))
                await glide(to: to, seconds: .random(in: 1.6...2.4))
            } else {
                let point = CGPoint(x: .random(in: 24...(size.width - 24)),
                                    y: .random(in: 20...(size.height - 20)))
                await glide(to: point, seconds: .random(in: 2.5...5))
            }
            // A random pause before the next move.
            try? await Task.sleep(for: .seconds(.random(in: 0.4...2.5)))
        }
    }

    private func glide(to point: CGPoint, seconds: Double) async {
        let from = position ?? point
        withAnimation(.easeInOut(duration: seconds)) {
            position = point
            tilt = max(-12, min(12, Double(point.x - from.x) / 12))
        }
        try? await Task.sleep(for: .seconds(seconds))
        withAnimation(.easeOut(duration: 0.6)) { tilt = 0 }
    }
}
