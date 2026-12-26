import SwiftUI
import UmbraKit

/// Umbra's own moving picture of an exercise or stretch. The body parts it works light up.
struct FigureView: View {
    let id: String
    let areas: [BodyArea]
    /// Off in lists: a still figure costs nothing and keeps the page calm.
    var moves = false
    /// How long it stays in the last pose, for a stretch you hold.
    var hold: Double?
    /// The other side of a stretch.
    var mirrored = false
    /// Something else is in front of it.
    var covered = false
    @State private var start = Date()
    @State private var onScreen = true
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ movement: Movement, moves: Bool = false) {
        id = movement.id
        areas = movement.areas
        self.moves = moves && MovingPictures.has(movement.id)
    }

    init(_ lift: Lift, moves: Bool = false) {
        id = lift.id
        areas = lift.areas
        self.moves = moves && MovingPictures.has(lift.id)
    }

    init(_ stretch: Stretch, moves: Bool = false, mirrored: Bool = false, covered: Bool = false) {
        id = stretch.id
        areas = stretch.areas
        self.moves = moves
        self.mirrored = mirrored
        self.covered = covered
        hold = stretch.isDynamic ? nil : 2.5
    }

    var body: some View {
        if let figure = Figure.named(id) {
            let ink = FigureInk(areas: areas)
            Group {
                if moves, !reduceMotion, !AppModel.isUITesting {
                    // Stands still when you can't see it: scrolled away, behind another page or on another tab.
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: covered || !onScreen || model.visibleTab != .training)) { timeline in
                        canvas(figure, figure.joints(at: timeline.date.timeIntervalSince(start), hold: hold), ink)
                    }
                    .onGeometryChange(for: Bool.self) { proxy in
                        let frame = CGRect(origin: .zero, size: proxy.size)
                        return (proxy.bounds(of: .scrollView) ?? frame).intersects(frame)
                    } action: { onScreen = $0 }
                } else {
                    canvas(figure, figure.still, ink)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(x: mirrored ? -1 : 1, y: 1)
            .accessibilityHidden(true)
        }
    }

    private func canvas(_ figure: Figure, _ joints: Figure.Joints, _ ink: FigureInk) -> some View {
        Canvas { context, size in
            FigurePainter(figure: figure, joints: joints, ink: ink, size: size).draw(in: context)
        }
    }
}

/// The colors of the theme, read outside the drawing so a new theme redraws the figure.
private struct FigureInk {
    let body = Theme.paper, lit = Theme.accent, floor = Theme.hairline, gear = Theme.mist, band = Theme.amber
    /// The first two body parts are what the move is for; more would light up the whole body.
    private let areas: Set<BodyArea>

    init(areas: [BodyArea]) { self.areas = Set(areas.prefix(2)) }

    func color(_ parts: BodyArea...) -> Color { areas.isDisjoint(with: parts) ? body : lit }
}

private struct FigurePainter {
    let figure: Figure
    let joints: Figure.Joints
    let ink: FigureInk
    let size: CGSize

    private var unit: Double { Double(min(size.width, size.height)) / figure.size }

    private func place(_ point: Figure.Point) -> CGPoint {
        let x: Double = (point.x - figure.left) * unit
        let y: Double = Double(size.height) - (point.y - figure.bottom) * unit
        return CGPoint(x: x, y: y)
    }

    private func place(_ x: Double, _ y: Double) -> CGPoint { place(Figure.Point(x: x, y: y)) }

    func draw(in context: GraphicsContext) {
        drawFloor(in: context)
        // Walls and benches stay in the background, as one faint layer.
        var room = context
        room.opacity = 0.35
        room.drawLayer { layer in
            for prop in figure.props where prop.isRoom { draw(prop, in: layer) }
        }
        for prop in figure.props where !prop.isRoom && !prop.isHeld { draw(prop, in: context) }

        // From the side the far arm and leg are behind you: fainter, as one layer so the joints don't show.
        var far = context
        if !figure.isFront { far.opacity = 0.42 }
        far.drawLayer { layer in
            drawLeg(joints.farLeg, toe: joints.farToe, in: layer)
            drawArm(joints.farArm, in: layer)
        }
        if figure.isFront { limb(joints.nearArm.root, joints.farArm.root, 0.13, 0.13, ink.body, in: context) }
        drawBack(in: context)
        limb(joints.shoulders, joints.head, 0.09, 0.08, ink.color(.neck), in: context)
        dot(joints.head, 0.23, ink.body, in: context)
        drawLeg(joints.nearLeg, toe: joints.nearToe, in: context)
        drawArm(joints.nearArm, in: context)

        for prop in figure.props where prop.isHeld { draw(prop, in: context) }
    }

    // MARK: Body

    private func drawLeg(_ leg: Figure.Limb, toe: Figure.Point, in context: GraphicsContext) {
        limb(leg.root, leg.joint, 0.17, 0.115, ink.color(.quads, .hamstrings), in: context)
        limb(leg.joint, leg.end, 0.11, 0.07, ink.color(.calves, .ankles), in: context)
        limb(leg.end, toe, 0.07, 0.05, ink.body, in: context)
    }

    private func drawArm(_ arm: Figure.Limb, in context: GraphicsContext) {
        limb(arm.root, arm.joint, 0.11, 0.085, ink.color(.shoulders), in: context)
        limb(arm.joint, arm.end, 0.08, 0.06, ink.color(.wrists), in: context)
    }

    private func drawBack(in context: GraphicsContext) {
        let extra = figure.isFront ? 0.05 : 0, pieces = 16
        for piece in 1...pieces {
            let from = Double(piece - 1) / Double(pieces), to = Double(piece) / Double(pieces)
            let color = to > 0.55 ? ink.color(.chest, .upperBack) : to > 0.15 ? ink.color(.core, .lowerBack) : ink.color(.hips, .glutes)
            limb(joints.spine(from), joints.spine(to), 0.19 + 0.05 * from + extra, 0.19 + 0.05 * to + extra, color, in: context)
        }
    }

    // MARK: Room and gear

    private func drawFloor(in context: GraphicsContext) {
        if figure.isOnMat {
            let middle = figure.left + figure.size / 2
            let mat = rect(from: middle - 0.62, to: middle + 0.62, top: figure.top + 0.02, bottom: -0.02)
            context.fill(Path(roundedRect: mat, cornerRadius: CGFloat(0.1 * unit)), with: .color(ink.floor.opacity(0.5)))
        } else {
            var line = Path()
            line.move(to: place(figure.left, 0))
            line.addLine(to: place(figure.left + figure.size, 0))
            context.stroke(line, with: .color(ink.floor), lineWidth: 1)
        }
    }

    private func draw(_ prop: Figure.Prop, in context: GraphicsContext) {
        switch prop {
        case .bench(let from, let to, let height):
            for x in [from + 0.1, to - 0.1] {
                limb(.init(x: x, y: height - 0.06), .init(x: x, y: 0.03), 0.04, 0.04, ink.gear, in: context)
            }
            context.fill(Path(roundedRect: rect(from: from, to: to, top: height, bottom: height - 0.09), cornerRadius: CGFloat(0.04 * unit)), with: .color(ink.gear))
        case .box(let from, let to, let height):
            context.fill(Path(roundedRect: rect(from: from, to: to, top: height, bottom: 0), cornerRadius: CGFloat(0.03 * unit)), with: .color(ink.gear))
        case .wall(let x):
            context.fill(Path(rect(from: x > 0 ? x : x - 0.06, to: x > 0 ? x + 0.06 : x, top: figure.top, bottom: 0)), with: .color(ink.gear))
        case .post(let x):
            limb(.init(x: x + 0.06, y: 0), .init(x: x + 0.06, y: figure.top), 0.07, 0.07, ink.gear, in: context)
        case .bar(let point):
            dot(point, 0.09, ink.gear, in: context)
        case .rail(let from, let to, let height):
            limb(.init(x: from, y: height), .init(x: to, y: height), 0.05, 0.05, ink.gear, in: context)
        case .band(let from, let to):
            limb(joints.point(from), joints.point(to), 0.025, 0.025, ink.band, in: context)
        case .pole(let from, let to):
            limb(joints.point(from), joints.point(to), 0.045, 0.045, ink.gear, in: context)
        case .ball(let anchor):
            dot(joints.point(anchor), 0.24, ink.gear, in: context)
        case .kettlebell(let anchor):
            let hand = joints.point(anchor)
            limb(hand, .init(x: hand.x, y: hand.y - 0.1), 0.05, 0.08, ink.gear, in: context)
            dot(.init(x: hand.x, y: hand.y - 0.12), 0.19, ink.gear, in: context)
        case .plate(let anchor):
            ring(joints.point(anchor), 0.3, in: context)
        case .trapBar(let anchor):
            ring(joints.point(anchor), 0.42, in: context)
        case .dumbbell(let anchor):
            let hand = joints.point(anchor)
            limb(.init(x: hand.x - 0.1, y: hand.y), .init(x: hand.x + 0.1, y: hand.y), 0.04, 0.04, ink.gear, in: context)
            for x in [hand.x - 0.1, hand.x + 0.1] {
                limb(.init(x: x, y: hand.y - 0.03), .init(x: x, y: hand.y + 0.03), 0.07, 0.07, ink.gear, in: context)
            }
        }
    }

    // MARK: Shapes

    private func rect(from: Double, to: Double, top: Double, bottom: Double) -> CGRect {
        let corner = place(from, top)
        let width: Double = (to - from) * unit, height: Double = (top - bottom) * unit
        return CGRect(origin: corner, size: CGSize(width: width, height: height))
    }

    private func dot(_ point: Figure.Point, _ width: Double, _ color: Color, in context: GraphicsContext) {
        context.fill(Path(ellipseIn: square(around: point, width * unit)), with: .color(color))
    }

    /// A weight plate: a disc with a hole.
    private func ring(_ point: Figure.Point, _ width: Double, in context: GraphicsContext) {
        let line = CGFloat(width * unit * 0.42)
        context.stroke(Path(ellipseIn: square(around: point, width * unit * 0.58)), with: .color(ink.gear), lineWidth: line)
    }

    private func square(around point: Figure.Point, _ width: Double) -> CGRect {
        let center = place(point)
        return CGRect(x: Double(center.x) - width / 2, y: Double(center.y) - width / 2, width: width, height: width)
    }

    /// A round-ended line that gets thinner toward the end.
    private func limb(_ from: Figure.Point, _ to: Figure.Point, _ first: Double, _ second: Double, _ color: Color, in context: GraphicsContext) {
        dot(from, first, color, in: context)
        dot(to, second, color, in: context)
        let dx = to.x - from.x, dy = to.y - from.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > 0.001 else { return }
        let nx = -dy / length / 2, ny = dx / length / 2
        var side = Path()
        side.addLines([place(from.x + nx * first, from.y + ny * first), place(to.x + nx * second, to.y + ny * second),
                       place(to.x - nx * second, to.y - ny * second), place(from.x - nx * first, from.y - ny * first)])
        side.closeSubpath()
        context.fill(side, with: .color(color))
    }
}
