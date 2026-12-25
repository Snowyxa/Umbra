import SwiftUI
import UmbraKit

/// The button that opens today's stretch: a pixel moon that fills with light as you stretch more this week
/// (the Bend-O-Meter). The drawing is worked out in `PixelMoon`.
struct StretchMoon: View {
    let reading: BendMeter.Reading
    /// False while you're on another page of Training.
    let isShown: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var light = 0.0

    /// One square of the drawing, in points.
    private static let square: CGFloat = 4
    static let size = square * CGFloat(PixelMoon.width)

    var body: some View {
        ZStack {
            Stars(isStill: reduceMotion || AppModel.isUITesting || !isShown || model.visibleTab != .training)
            MoonPicture(light: light, sign: reading.stretchedToday ? .tick : .play, square: Self.square)
                .frame(width: Self.size, height: Self.size)
                .shadow(color: Theme.accent.opacity(0.12 + 0.2 * light), radius: 24)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.size + 44)
        .onChange(of: reading.score, initial: true) { shine() }
        .onChange(of: model.visibleTab) { _, tab in
            guard tab == .training, !reduceMotion else { return }
            light = 0
            shine()
        }
    }

    private func shine() {
        let target = PixelMoon.light(score: reading.score)
        guard !reduceMotion else { light = target; return }
        withAnimation(.easeOut(duration: 1.1).delay(0.1)) { light = target }
    }
}

/// `Animatable`, so the light slides over the moon instead of jumping.
private struct MoonPicture: View, Animatable {
    var light: Double
    let sign: PixelMoon.Sign
    let square: CGFloat

    var animatableData: Double {
        get { light }
        set { light = newValue }
    }

    var body: some View {
        Canvas { context, _ in
            for (shade, squares) in PixelMoon.squares(light: light, sign: sign) {
                var path = Path()
                for spot in squares {
                    path.addRect(CGRect(x: CGFloat(spot.x) * square, y: CGFloat(spot.y) * square, width: square, height: square))
                }
                for color in Self.colors(shade) { context.fill(path, with: .color(color), style: FillStyle(antialiased: false)) }
            }
        }
    }

    /// Painted over each other: white with more and more of the theme's own colour.
    private static func colors(_ shade: PixelMoon.Shade) -> [Color] {
        switch shade {
        case .lit(let level): return [.white, Theme.accent.opacity([0.14, 0.42, 0.68, 1][level])]
        case .dark: return [Theme.cardRaised]
        case .darkEdge: return [Theme.cardRaised, Theme.accent.opacity(0.1)]
        case .signOnLight: return [Color(red: 0.05, green: 0.13, blue: 0.2)]
        case .signOnDark: return [Theme.accent]
        }
    }
}

/// A few pixel stars around the moon. Now and then one goes dim.
private struct Stars: View {
    let isStill: Bool

    /// From the middle of the moon, in points.
    private static let places: [CGPoint] = [
        CGPoint(x: -116, y: 68), CGPoint(x: -124, y: -100), CGPoint(x: -160, y: 72), CGPoint(x: -140, y: -20),
        CGPoint(x: -60, y: -120), CGPoint(x: 160, y: 0), CGPoint(x: -124, y: 40), CGPoint(x: 28, y: 124),
        CGPoint(x: -168, y: 16), CGPoint(x: 124, y: 24), CGPoint(x: -148, y: -92), CGPoint(x: -148, y: 104),
        CGPoint(x: 96, y: 108), CGPoint(x: 156, y: 92), CGPoint(x: 156, y: -32), CGPoint(x: 64, y: -120),
        CGPoint(x: -148, y: 48), CGPoint(x: -128, y: 12), CGPoint(x: 148, y: -96), CGPoint(x: 0, y: -128),
        CGPoint(x: 128, y: -8), CGPoint(x: -60, y: 120), CGPoint(x: 120, y: 72), CGPoint(x: 164, y: -112)
    ]

    var body: some View {
        // Two looks a second is all a twinkle needs.
        TimelineView(.periodic(from: .now, by: isStill ? 3600 : 0.5)) { timeline in
            let beat = isStill ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate * 2)
            Canvas { context, size in
                for (index, place) in Self.places.enumerated() {
                    let isDim = !isStill && (beat + index * 7) % 13 < 2
                    let strength = isDim ? 0.12 : [0.3, 0.55, 0.9][index % 3]
                    let spot = CGPoint(x: (size.width / 2).rounded() + place.x, y: (size.height / 2).rounded() + place.y)
                    context.fill(Path(CGRect(origin: spot, size: CGSize(width: 3, height: 3))), with: .color(Theme.paper.opacity(strength)))
                    guard index % 8 == 5, !isDim else { continue }
                    // A bigger one, with four rays.
                    for ray in [CGPoint(x: 3, y: 0), CGPoint(x: -3, y: 0), CGPoint(x: 0, y: 3), CGPoint(x: 0, y: -3)] {
                        context.fill(Path(CGRect(x: spot.x + ray.x, y: spot.y + ray.y, width: 3, height: 3)), with: .color(Theme.paper.opacity(0.3)))
                    }
                }
            }
        }
    }
}

/// Gives a little when you press it, like a real button.
struct MoonButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
