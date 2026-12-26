import Foundation

/// The animation around Umbra Age on the Health page.
public enum VortexStyle: String, Codable, CaseIterable, Sendable {
    /// A spiral galaxy.
    case galaxy
    /// The twisted ring of a fusion reactor.
    case stellarator
    /// A ball of dots: a loose cloud while Umbra learns you, a smooth ball once your age is known.
    case orb
    /// Like a tree: a ring for every night while Umbra learns you, then a ring for every year.
    case rings

    public var title: String {
        switch self {
        case .galaxy: return "Vortex"
        case .stellarator: return "Stellarator"
        case .orb: return "Orb"
        case .rings: return "Year rings"
        }
    }
}

/// What the animation knows about your Umbra Age.
public struct AgeLook: Equatable, Sendable {
    public enum Verdict: Equatable, Sendable { case calibrating, younger, same, older }

    public var verdict: Verdict
    public var age: Double?
    public var nights: Int
    public var nightsNeeded: Int

    public init(result: UmbraAge.Result?, calibration: Calibration) {
        age = result?.age
        nights = calibration.nightsRecorded
        nightsNeeded = max(1, calibration.nightsNeeded)
        guard let result else { verdict = .calibrating; return }
        // The same rounding as the words under the number.
        let difference = (result.difference * 10).rounded() / 10
        verdict = difference < 0 ? .younger : difference > 0 ? .older : .same
    }

    /// How long the change takes when your age shows for the first time.
    public static let revealSeconds = 3.0

    /// 0 = nothing known, 1 = your age is known. Every night brings it a little closer; `sinceReveal` plays the change.
    public func formed(sinceReveal seconds: TimeInterval? = nil) -> Double {
        let learning = 0.4 * min(1, max(0, Double(nights) / Double(nightsNeeded)))
        guard verdict != .calibrating else { return learning }
        guard let seconds, seconds < Self.revealSeconds else { return 1 }
        let t = max(0, seconds) / Self.revealSeconds
        return learning + (1 - learning) * t * t * (3 - 2 * t)
    }
}

/// One moment of the animation, ready to paint.
///
/// Painting 600 dots one by one, 30 times a second, is what made it stutter. So dots with about the same brightness
/// share a layer, and a whole layer is one stroke of paint: at most `2 × levels` of them, however many dots there are.
public struct VortexFrame: Sendable {
    public struct Dot: Equatable, Sendable {
        public var x, y, diameter: Double
    }

    public struct Line: Equatable, Sendable {
        /// x and y of each corner. The line is closed.
        public var points: [(x: Double, y: Double)]

        public static func == (a: Line, b: Line) -> Bool { a.points.elementsEqual(b.points) { $0 == $1 } }
    }

    public struct Layer: Equatable, Sendable {
        /// In the text colour instead of the animation's own colour.
        public var isBright: Bool
        public var opacity: Double
        public var dots: [Dot] = []
        public var lines: [Line] = []
        public var lineWidth = 0.0
    }

    public static let levels = 8

    /// Dim (far away) first, so the near dots end up on top.
    public internal(set) var layers: [Layer]

    init() {
        layers = (0..<Self.levels * 2).map { Layer(isBright: $0 % 2 == 1, opacity: (Double($0 / 2) + 0.5) / Double(Self.levels)) }
    }

    private func layer(_ opacity: Double, bright: Bool) -> Int {
        min(Self.levels - 1, max(0, Int(opacity * Double(Self.levels)))) * 2 + (bright ? 1 : 0)
    }

    mutating func add(_ dot: Dot, opacity: Double, bright: Bool) {
        // Too faint to see.
        guard opacity > 0.03, dot.diameter > 0 else { return }
        layers[layer(opacity, bright: bright)].dots.append(dot)
    }

    mutating func add(_ line: Line, width: Double, opacity: Double, bright: Bool) {
        guard opacity > 0.03 else { return }
        let index = layer(opacity, bright: bright)
        layers[index].lines.append(line)
        layers[index].lineWidth = width
    }
}

/// Where every dot is at a moment. Real perspective: near dots are bigger and brighter, far ones small and dim.
/// It turns at one steady speed and follows nothing: not your heart rate, not the band.
public enum Vortex {
    /// - Parameters:
    ///   - tilt: how far it slopes towards you, in radians (0 = seen from straight above).
    ///   - formed: see `AgeLook.formed`. The vortex and the stellarator always look the same.
    public static func frame(_ style: VortexStyle, width: Double, height: Double, time: TimeInterval, tilt: Double,
                             look: AgeLook, formed: Double) -> VortexFrame {
        let view = View(centerX: width / 2, centerY: height / 2, side: min(width, height), wide: min(width, height * 1.6),
                        // A very slow, small sway.
                        tilt: tilt + 0.03 * sin(time * 0.12))
        var frame = VortexFrame()
        switch style {
        case .galaxy: galaxy(&frame, view, time)
        case .stellarator: stellarator(&frame, view, time)
        case .orb: orb(&frame, view, time, formed: formed)
        case .rings: rings(&frame, view, time, look: look, formed: formed)
        }
        return frame
    }

    // MARK: - Seen from a distance

    /// Viewer distance in radii: smaller = stronger perspective.
    private static let camera = 2.8
    /// One steady spin. Never changes, so it never jumps.
    private static let spin = 0.31

    private struct View {
        let centerX, centerY, side, wide, tilt, cosTilt, sinTilt: Double

        init(centerX: Double, centerY: Double, side: Double, wide: Double, tilt: Double) {
            (self.centerX, self.centerY, self.side, self.wide, self.tilt) = (centerX, centerY, side, wide, tilt)
            cosTilt = cos(tilt)
            sinTilt = sin(tilt)
        }

        /// Point (x, y on the floor, z up) → place on screen, and depth (+ = nearer).
        func project(_ x: Double, _ y: Double, _ z: Double, radius: Double) -> (x: Double, y: Double, depth: Double, scale: Double) {
            let depth = y * sinTilt + z * cosTilt
            let scale = Vortex.camera / (Vortex.camera - depth)
            return (centerX + x * scale * radius, centerY + (y * cosTilt - z * sinTilt) * scale * radius, depth, scale)
        }

        /// Dots right behind the words fade, so the middle stays clear.
        func clearing(_ x: Double, _ y: Double) -> Double {
            let dx = (x - centerX) / 105, dy = (y - centerY) / 52
            return min(1, max(0.08, ((dx * dx + dy * dy).squareRoot() - 0.55) / 0.6))
        }

        /// `glow` 0…1 sets brightness and size.
        func paint(_ frame: inout VortexFrame, _ x: Double, _ y: Double, _ z: Double, radius: Double,
                   size: Double, glow: Double, bright: Bool) {
            let point = project(x, y, z, radius: radius)
            let nearness = min(1, max(0, (point.depth + 1) / 2))   // 0 far … 1 near
            frame.add(.init(x: point.x, y: point.y, diameter: size * (0.6 + 0.6 * glow) * point.scale),
                      opacity: (0.12 + 0.88 * glow) * (0.35 + 0.65 * nearness) * clearing(point.x, point.y), bright: bright)
        }
    }

    // MARK: - Vortex

    private struct Star { var r, angle, height, size: Double; var bright: Bool }

    /// 3 spiral arms plus loose dust, seeded so the picture is the same every time.
    /// The disc is thicker near the middle, like a real galaxy's bulge.
    private static let stars: [Star] = {
        var random = SplitMix(seed: 7)
        return (0..<420).map { index in
            let arm = Double(index % 3) * (2 * .pi / 3)
            let r = 0.12 + 0.88 * random.next().squareRoot()
            let spread = (random.next() - 0.5) * (index % 6 == 0 ? 1.4 : 0.35)
            let height = (random.next() - 0.5) * 0.28 * (1.1 - r)
            return Star(r: r, angle: arm + r * 4.2 + spread, height: height, size: 1 + 2.3 * random.next(), bright: random.next() > 0.75)
        }
    }()

    private static func galaxy(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval) {
        for star in stars {
            // The whole disc turns as one, so the arms keep their shape.
            let angle = star.angle + time * spin
            // Brightest halfway out, fading at the hole in the middle and at the rim.
            view.paint(&frame, cos(angle) * star.r, sin(angle) * star.r, star.height, radius: view.wide * 0.4,
                       size: star.size, glow: sin(.pi * min(1, (star.r - 0.1) / 0.9)), bright: star.bright)
        }
    }

    // MARK: - Stellarator

    /// Rides a field line: `phi` around the ring, `theta` around the tube.
    private struct Particle { var phi, theta, depthIn, size: Double; var bright: Bool }

    private static let particles: [Particle] = {
        var random = SplitMix(seed: 11)
        return (0..<460).map { _ in
            Particle(phi: random.next() * 2 * .pi, theta: random.next() * 2 * .pi, depthIn: 0.55 + 0.45 * random.next().squareRoot(),
                     size: 0.9 + 2.2 * random.next(), bright: random.next() > 0.75)
        }
    }()

    /// Five field periods, like Wendelstein 7-X: the ring wobbles in and out and up and down,
    /// and its bean-shaped cross-section turns as you go around.
    private static let periods = 5.0
    /// How far a field line turns around the tube per trip around the ring (the "twist").
    private static let iota = 0.9

    private static func stellarator(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval) {
        let flow = time * spin * 0.9
        for particle in particles {
            let phi = particle.phi + flow
            // Following the field line: going around the ring also turns you around the tube.
            let theta = particle.theta + iota * flow * 2
            let n = periods * phi
            // The cross-section: an ellipse that turns half around per period.
            let u = 0.2 * particle.depthIn * cos(theta), v = 0.11 * particle.depthIn * sin(theta)
            let c = cos(n / 2), s = sin(n / 2)
            // A wide ring (room for the words) whose radius wobbles 5 times, and that rises and dips.
            let ring = 0.86 + 0.07 * cos(n) + u * c - v * s
            view.paint(&frame, cos(phi) * ring, sin(phi) * ring, 0.1 * sin(n) + u * s + v * c, radius: view.wide * 0.35,
                       size: particle.size, glow: 0.35 + 0.65 * particle.depthIn * particle.depthIn, bright: particle.bright)
        }
    }

    // MARK: - Orb

    /// A place on the ball, and where the dot drifts while the ball isn't one yet.
    private struct Speck { var x, y, z, out, phase, size: Double; var bright: Bool }

    private static let specks: [Speck] = {
        var random = SplitMix(seed: 23)
        let count = 440
        return (0..<count).map { index in
            // Evenly spread over the ball (a Fibonacci sphere).
            let z = 1 - 2 * (Double(index) + 0.5) / Double(count)
            let r = (1 - z * z).squareRoot(), angle = Double(index) * 2.399963
            return Speck(x: cos(angle) * r, y: sin(angle) * r, z: z, out: random.next(), phase: random.next() * 2 * .pi,
                         size: 1.3 + 1.5 * random.next(), bright: random.next() > 0.8)
        }
    }()

    private static func orb(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, formed: Double) {
        let c = cos(time * spin * 0.8), s = sin(time * spin * 0.8)
        let loose = 1 - formed
        for speck in specks {
            // Known: one slow swell rolls over the ball. Learning: every dot drifts by itself, some far off.
            let swell = formed * 0.05 * sin(3 * speck.z + 2 * speck.x - time * 1.1)
            let drift = loose * (0.6 * speck.out - 0.4 + 0.06 * sin(time * 0.7 + speck.phase))
            let r = 1 + swell + drift
            let glow = (0.45 + 0.4 * formed) * (1 - 0.45 * loose * speck.out) + 3 * swell
            view.paint(&frame, (speck.x * c - speck.y * s) * r, (speck.x * s + speck.y * c) * r, speck.z * r, radius: view.side * 0.35,
                       size: speck.size, glow: min(1, max(0, glow)), bright: speck.bright)
        }
    }

    // MARK: - Year rings

    /// A ring for every night so far, or for every year of your Umbra Age. Above 30 a ring is two years: they'd run together.
    static func ringCount(_ look: AgeLook) -> Int {
        guard let age = look.age else { return look.nightsNeeded }
        let years = max(1, Int(age.rounded()))
        return years > 30 ? min(45, (years + 1) / 2) : years
    }

    /// Corners per ring: enough to look round.
    private static let corners = 72

    private static func rings(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, look: AgeLook, formed: Double) {
        // Flatter than the others: the rings have to stay around the words.
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.5)
        let count = ringCount(look), isKnown = look.age != nil
        let step = 0.42 / Double(max(12, count))
        // Rough like young wood while learning, calm when it's known.
        let rough = 0.034 - 0.02 * formed
        for ring in 0..<count {
            let i = Double(ring)
            // Once known they grow from the inside out while it changes.
            let grown = isKnown ? min(1, max(0, formed * Double(count + 4) - i) / 4) : 1
            guard grown > 0 else { continue }
            let base = 0.58 + step * (i + 0.5)
            var points: [(x: Double, y: Double)] = []
            points.reserveCapacity(corners)
            for corner in 0..<corners {
                let angle = Double(corner) / Double(corners) * 2 * .pi
                // Neighbours wobble almost the same, like in a real tree.
                let wobble = sin(3 * angle + i * 0.16 + time * 0.22) + 0.6 * sin(5 * angle - i * 0.11 - time * 0.16)
                let r = base + rough * wobble
                let point = view.project(cos(angle) * r, sin(angle) * r, 0, radius: view.side * 0.43)
                points.append((point.x, point.y))
            }
            // Light travels outwards, one ring at a time.
            let light = 0.5 + 0.5 * sin(i * 0.55 - time * 1.3)
            let recorded = isKnown || ring < look.nights
            // A night still to come is only a faint line.
            let opacity = recorded ? (0.38 + 0.6 * light * light) * grown : 0.1
            frame.add(.init(points: points), width: recorded ? 1.3 : 0.7, opacity: opacity, bright: isKnown && ring == count - 1)
        }
    }
}

/// Tiny seeded random numbers (0 ..< 1), so the picture is the same every time.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}
