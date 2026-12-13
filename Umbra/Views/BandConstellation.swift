import SwiftUI

/// The band drawn as a star sign: white stars joined by faint lines.
/// Points come from design/band_constellation.py (run it with --swift to regenerate).
struct BandConstellation: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion || AppModel.isUITesting {
            Canvas { context, size in Self.draw(in: &context, size: size, time: 0) }
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 20)) { timeline in
                Canvas { context, size in
                    Self.draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
        }
    }

    struct Star {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
    }

    static let stars: [Star] = [
        Star(x: 0.19, y: 0.13, size: 0.6),
        Star(x: 0.05, y: 0.3, size: 0.8),
        Star(x: 0.03, y: 0.55, size: 0.55),
        Star(x: 0.12, y: 0.79, size: 0.9),
        Star(x: 0.31, y: 0.94, size: 0.6),
        Star(x: 0.55, y: 0.97, size: 0.75),
        Star(x: 0.8, y: 0.88, size: 0.6),
        Star(x: 0.95, y: 0.7, size: 1.0),
        Star(x: 0.33, y: 0.28, size: 0.5),
        Star(x: 0.22, y: 0.45, size: 0.7),
        Star(x: 0.23, y: 0.66, size: 0.45),
        Star(x: 0.36, y: 0.8, size: 0.65),
        Star(x: 0.52, y: 0.77, size: 0.5),
        Star(x: 0.325, y: 0.075, size: 1.2),
        Star(x: 0.435, y: 0.005, size: 0.8),
        Star(x: 0.835, y: 0.625, size: 1.3),
        Star(x: 0.725, y: 0.695, size: 0.9),
        Star(x: 0.645, y: 0.571, size: 0.55),
        Star(x: 0.755, y: 0.501, size: 0.55),
    ]
    static let lines: [(Int, Int)] = [
        (0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (0, 13), (7, 15), (8, 9), (9, 10), (10, 11), (11, 12), (12, 8), (13, 14), (14, 15), (15, 16), (16, 13), (17, 18)
    ]

    /// Faint dust behind the sign, fixed so it doesn't jump around.
    static let dust: [CGPoint] = {
        var seed: UInt64 = 7
        func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        return (0..<26).map { _ in CGPoint(x: next(), y: next()) }
    }()

    static func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let side = min(size.width, size.height)
        let pad = side * 0.08
        let scale = side - pad * 2
        let origin = CGPoint(x: (size.width - side) / 2 + pad, y: (size.height - side) / 2 + pad)
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + x * scale, y: origin.y + y * scale)
        }

        for (index, spot) in dust.enumerated() {
            let p = point(spot.x * 1.1 - 0.05, spot.y * 1.1 - 0.05)
            let r = side / 320
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.08 + Double(index % 4) * 0.04)))
        }

        var path = Path()
        for (a, b) in lines {
            path.move(to: point(stars[a].x, stars[a].y))
            path.addLine(to: point(stars[b].x, stars[b].y))
        }
        context.stroke(path, with: .color(.white.opacity(0.26)), lineWidth: max(0.5, side / 420))

        for (index, star) in stars.enumerated() {
            let p = point(star.x, star.y)
            // Each star breathes slowly at its own pace.
            let twinkle = 0.75 + 0.25 * sin(time * (0.6 + Double(index % 5) * 0.17) + Double(index))
            let r = side / 120 * star.size
            let glow = r * 4
            context.fill(
                Path(ellipseIn: CGRect(x: p.x - glow, y: p.y - glow, width: glow * 2, height: glow * 2)),
                with: .radialGradient(
                    Gradient(colors: [.white.opacity(0.32 * twinkle), .white.opacity(0)]),
                    center: p, startRadius: 0, endRadius: glow
                )
            )
            context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                         with: .color(.white.opacity(0.7 + 0.3 * twinkle)))
        }
    }
}
