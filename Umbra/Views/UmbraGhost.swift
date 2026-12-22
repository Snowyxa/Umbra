import SwiftUI

/// Umbra's ghost, drawn with smooth shapes so it's sharp at every size. The curl on its head is the logo's blade.
/// `peek` fills a round bubble: the body runs into the edge, as if it lives in there. `whole` floats on its own.
struct UmbraGhost: View, Animatable {
    enum Pose { case peek, whole }

    var pose: Pose = .whole
    /// 1 = eyes open, 0 = closed.
    var eyes: Double = 1
    /// −1 looks left, 1 looks right.
    var look: Double = 0
    var mouthOpen = false
    /// Sways the hem (radians).
    var sway: Double = 0

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(eyes, look) }
        set { eyes = newValue.first; look = newValue.second }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            // Drawn on a 100 × 100 sheet. In the bubble it's a bit bigger than the bubble, so its sides touch the edge.
            let zoom = pose == .peek ? 1.1 : 0.96
            context.translateBy(x: (size.width - side * zoom) / 2, y: pose == .peek ? side * 0.075 : side * 0.02)
            context.scaleBy(x: side * zoom / 100, y: side * zoom / 100)

            context.fill(shape, with: .linearGradient(Gradient(colors: [Color(hex: 0x5673BE), Color(hex: 0x2E3E74), Color(hex: 0x1B2547)]),
                                                      startPoint: CGPoint(x: 10, y: 0), endPoint: CGPoint(x: 90, y: 100)))
            var shine = Path()
            shine.move(to: CGPoint(x: 21.5, y: 46))
            shine.addCurve(to: CGPoint(x: 44, y: 18.5), control1: CGPoint(x: 23, y: 32), control2: CGPoint(x: 31, y: 21.5))
            context.stroke(shine, with: .color(Theme.accent.opacity(0.6)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))

            for x in [36.0, 64.0] { drawEye(at: x, in: &context) }
            for x in [25.0, 75.0] {
                context.fill(Path(ellipseIn: CGRect(x: x - 5, y: 59, width: 10, height: 6)), with: .color(Color(hex: 0xFF9EC0).opacity(0.5)))
            }
            if mouthOpen {
                context.fill(Path(ellipseIn: CGRect(x: 46, y: 60.5, width: 8, height: 7)), with: .color(Color(hex: 0x0A1020)))
            } else {
                var smile = Path()
                smile.move(to: CGPoint(x: 45, y: 62))
                smile.addQuadCurve(to: CGPoint(x: 55, y: 62), control: CGPoint(x: 50, y: 67))
                context.stroke(smile, with: .color(Self.light), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }

    private static let light = Color(hex: 0xECFAFF)

    private func drawEye(at x: Double, in context: inout GraphicsContext) {
        guard eyes > 0.25 else {
            var lid = Path()
            lid.move(to: CGPoint(x: x - 7, y: 51))
            lid.addQuadCurve(to: CGPoint(x: x + 7, y: 51), control: CGPoint(x: x, y: 57))
            context.stroke(lid, with: .color(Self.light), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            return
        }
        let shift = look * 2.4
        func oval(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Path {
            Path(ellipseIn: CGRect(x: cx - rx, y: 50 + (cy - 50) * eyes - ry * eyes, width: rx * 2, height: ry * 2 * eyes))
        }
        context.fill(oval(x, 50, 8.6, 11), with: .color(Self.light))
        context.fill(oval(x + shift, 51.5, 5.6, 7.6), with: .color(Color(hex: 0x0A1020)))
        context.fill(oval(x + shift + 2, 48, 2.3, 2.3), with: .color(.white))
        context.fill(oval(x + shift - 2, 55, 1.1, 1.1), with: .color(Theme.accent))
    }

    private var shape: Path {
        var path = Path()
        func curve(_ x: Double, _ y: Double, _ a: (Double, Double), _ b: (Double, Double)) {
            path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: a.0, y: a.1), control2: CGPoint(x: b.0, y: b.1))
        }
        path.move(to: CGPoint(x: 16, y: 50))
        curve(50, 13, (16, 26), (30, 13))
        curve(61, 14.5, (54, 13), (58, 13.5))
        curve(80, 5, (64, 8), (71, 4))
        curve(75, 21, (75, 9), (74, 14))
        curve(84, 50, (81, 29), (84, 39))
        switch pose {
        case .peek:
            curve(110, 120, (84, 80), (92, 92))
            path.addLine(to: CGPoint(x: -10, y: 120))
            curve(16, 50, (8, 92), (16, 80))
        case .whole:
            let wave = sin(sway) * 2
            path.addLine(to: CGPoint(x: 84, y: 90))
            curve(70, 90, (82, 97 + wave), (73, 97 + wave))
            curve(57, 90, (67, 84 - wave), (60, 84 - wave))
            curve(43, 90, (54, 97 - wave), (46, 97 - wave))
            curve(30, 90, (40, 84 + wave), (33, 84 + wave))
            curve(16, 90, (27, 97 + wave), (18, 97 + wave))
        }
        path.closeSubpath()
        return path
    }
}

/// The ghost at home in its bubble. It costs almost nothing: no running clock, only a blink or a glance now and then,
/// and a little hop when you change tabs.
struct GhostInBubble: View {
    let size: CGFloat
    /// Changing this makes it hop.
    var hop: String = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var eyes = 1.0
    @State private var look = 0.0
    @State private var lift: CGFloat = 0

    private var still: Bool { reduceMotion || AppModel.isUITesting }

    var body: some View {
        UmbraGhost(pose: .peek, eyes: eyes, look: look)
            .frame(width: size, height: size)
            .offset(y: lift)
            .clipShape(Circle())
            .task(id: phase) {
                guard phase == .active, !still else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 4...9)))
                    guard !Task.isCancelled else { return }
                    if Int.random(in: 0..<3) == 0 {
                        withAnimation(.easeInOut(duration: 0.3)) { look = [-1.0, 1.0, 0].randomElement() ?? 0 }
                    } else {
                        withAnimation(.easeIn(duration: 0.07)) { eyes = 0 }
                        try? await Task.sleep(for: .milliseconds(120))
                        withAnimation(.easeOut(duration: 0.1)) { eyes = 1 }
                    }
                }
            }
            .onChange(of: hop) {
                guard !still else { return }
                withAnimation(.easeOut(duration: 0.12)) { lift = -size * 0.09; look = -1 }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45).delay(0.12)) { lift = 0 }
                withAnimation(.easeInOut(duration: 0.3).delay(0.8)) { look = 0 }
            }
    }
}
