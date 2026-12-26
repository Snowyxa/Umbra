import Foundation

/// The animation around Umbra Age on the Health page.
public enum VortexStyle: String, Codable, CaseIterable, Sendable {
    /// A spiral galaxy.
    case galaxy
    /// The twisted ring of a fusion reactor.
    case stellarator
    /// A ball of dots: a loose cloud while Umbra learns you, a smooth ball once your age is known.
    case orb
    /// A solar eclipse: every night lights more of the ring, and once your age is known the rays burst out.
    case corona

    public var title: String {
        switch self {
        case .galaxy: return "Vortex"
        case .stellarator: return "Stellarator"
        case .orb: return "Orb"
        case .corona: return "Corona"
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
/// share a layer, and a whole layer is one stroke of paint: at most `3 × levels` of them, however many dots there are.
public struct VortexFrame: Sendable {
    public struct Dot: Equatable, Sendable {
        public var x, y, diameter: Double
    }

    /// Which of the theme's colours a dot gets, so every theme has its own mix.
    public enum Tone: Int, CaseIterable, Sendable {
        /// The theme's accent.
        case main
        /// The theme's second colour. Once your age is known: green or amber (orb and corona).
        case second
        /// The text colour, for a few sparks.
        case bright

        /// Random 0 ..< 1 → about half main, a third second, the rest sparks.
        init(_ random: Double) { self = random < 0.5 ? .main : random < 0.84 ? .second : .bright }
    }

    public struct Layer: Equatable, Sendable {
        public var tone: Tone
        public var opacity: Double
        public var dots: [Dot] = []
    }

    public static let levels = 8

    /// Dim (far away) first, so the near dots end up on top.
    public internal(set) var layers: [Layer]

    init() {
        layers = (0..<Self.levels).flatMap { level in
            Tone.allCases.map { Layer(tone: $0, opacity: (Double(level) + 0.5) / Double(Self.levels)) }
        }
    }

    mutating func add(_ dot: Dot, opacity: Double, tone: Tone) {
        // Too faint to see.
        guard opacity > 0.03, dot.diameter > 0 else { return }
        let level = min(Self.levels - 1, Int(opacity * Double(Self.levels)))
        layers[level * Tone.allCases.count + tone.rawValue].dots.append(dot)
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
        case .corona: corona(&frame, view, time, look: look, formed: formed)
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
                   size: Double, glow: Double, tone: VortexFrame.Tone) {
            let point = project(x, y, z, radius: radius)
            let nearness = min(1, max(0, (point.depth + 1) / 2))   // 0 far … 1 near
            frame.add(.init(x: point.x, y: point.y, diameter: size * (0.6 + 0.6 * glow) * point.scale),
                      opacity: (0.12 + 0.88 * glow) * (0.35 + 0.65 * nearness) * clearing(point.x, point.y), tone: tone)
        }
    }

    // MARK: - Vortex

    private struct Star { var r, angle, height, size: Double; var tone: VortexFrame.Tone }

    /// 3 spiral arms plus loose dust, seeded so the picture is the same every time.
    /// The disc is thicker near the middle, like a real galaxy's bulge.
    private static let stars: [Star] = {
        var random = SplitMix(seed: 7)
        return (0..<420).map { index in
            let arm = Double(index % 3) * (2 * .pi / 3)
            let r = 0.12 + 0.88 * random.next().squareRoot()
            let spread = (random.next() - 0.5) * (index % 6 == 0 ? 1.4 : 0.35)
            let height = (random.next() - 0.5) * 0.28 * (1.1 - r)
            return Star(r: r, angle: arm + r * 4.2 + spread, height: height, size: 1 + 2.3 * random.next(), tone: .init(random.next()))
        }
    }()

    private static func galaxy(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval) {
        for star in stars {
            // The whole disc turns as one, so the arms keep their shape.
            let angle = star.angle + time * spin
            // Brightest halfway out, fading at the hole in the middle and at the rim.
            view.paint(&frame, cos(angle) * star.r, sin(angle) * star.r, star.height, radius: view.wide * 0.4,
                       size: star.size, glow: sin(.pi * min(1, (star.r - 0.1) / 0.9)), tone: star.tone)
        }
    }

    // MARK: - Stellarator

    /// Rides a field line: `phi` around the ring, `theta` around the tube.
    private struct Particle { var phi, theta, depthIn, size: Double; var tone: VortexFrame.Tone }

    private static let particles: [Particle] = {
        var random = SplitMix(seed: 11)
        return (0..<460).map { _ in
            Particle(phi: random.next() * 2 * .pi, theta: random.next() * 2 * .pi, depthIn: 0.55 + 0.45 * random.next().squareRoot(),
                     size: 0.9 + 2.2 * random.next(), tone: .init(random.next()))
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
                       size: particle.size, glow: 0.35 + 0.65 * particle.depthIn * particle.depthIn, tone: particle.tone)
        }
    }

    // MARK: - Orb

    /// A place on the ball, and where the dot drifts while the ball isn't one yet.
    private struct Speck { var x, y, z, out, phase, size: Double; var tone: VortexFrame.Tone }

    private static let specks: [Speck] = {
        var random = SplitMix(seed: 23)
        let count = 440
        return (0..<count).map { index in
            // Evenly spread over the ball (a Fibonacci sphere).
            let z = 1 - 2 * (Double(index) + 0.5) / Double(count)
            let r = (1 - z * z).squareRoot(), angle = Double(index) * 2.399963
            return Speck(x: cos(angle) * r, y: sin(angle) * r, z: z, out: random.next(), phase: random.next() * 2 * .pi,
                         size: 1.3 + 1.5 * random.next(), tone: .init(random.next()))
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
                       size: speck.size, glow: min(1, max(0, glow)), tone: speck.tone)
        }
    }

    // MARK: - Corona

    /// A straight ray: dots on their way from the edge of the dark moon outwards, one behind the other.
    private struct Ray { var angle, length, start, speed, size: Double; var tone: VortexFrame.Tone }

    private static let rays: [Ray] = {
        var random = SplitMix(seed: 31)
        let count = 80
        return (0..<count).map { index in
            // Long and short take turns, like the drawing of a sun.
            let isLong = index % 2 == 0
            return Ray(angle: Double(index) / Double(count) * 2 * .pi, length: (isLong ? 0.75 : 0.4) + 0.25 * random.next(),
                       start: random.next(), speed: 0.035 + 0.02 * random.next(), size: isLong ? 3.0 : 2.3, tone: .init(random.next()))
        }
    }()
    private static let dotsPerRay = 6

    /// Dots in the bright edge itself.
    private static let edge = 130

    /// How far the light reaches: longer and shorter parts that slowly wander around.
    private static func reach(_ angle: Double, _ time: TimeInterval) -> Double {
        0.42 + 0.1 * sin(4 * angle + time * 0.15)
    }

    private static func corona(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, look: AgeLook, formed: Double) {
        // As good as flat towards you: the dark moon has to stay around the words.
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.15)
        let radius = view.side * 0.285
        // Every night lights more of the ring, clockwise from the top.
        let lit = look.age == nil ? min(1, Double(look.nights) / Double(look.nightsNeeded)) : 1
        func isLit(_ angle: Double) -> Bool {
            let turn = (angle / (2 * .pi) + 0.25).truncatingRemainder(dividingBy: 1)
            return (turn < 0 ? turn + 1 : turn) < lit
        }
        func add(_ angle: Double, _ distance: Double, size: Double, opacity: Double, tone: VortexFrame.Tone) {
            let point = view.project(cos(angle) * distance, sin(angle) * distance, 0, radius: radius)
            frame.add(.init(x: point.x, y: point.y, diameter: size * point.scale), opacity: min(1, opacity), tone: tone)
        }

        for ray in rays {
            let on = isLit(ray.angle)
            let length = reach(ray.angle, time) * ray.length * (on ? 0.5 + 0.5 * formed : 0.35)
            for step in 0..<dotsPerRay {
                let way = (ray.start + time * ray.speed + Double(step) / Double(dotsPerRay)).truncatingRemainder(dividingBy: 1)
                // Bright at the edge, gone at the end of its way. It also fades in, so nothing pops up.
                let fade = (1 - way * way) * min(1, way * 10)
                add(ray.angle, 1.05 + length * way, size: ray.size * (1 - 0.6 * way),
                    opacity: fade * (on ? 0.5 + 0.5 * formed : 0.16), tone: ray.tone)
            }
        }
        for index in 0..<edge {
            let angle = Double(index) / Double(edge) * 2 * .pi
            let on = isLit(angle)
            add(angle, 1, size: on ? 1.9 : 1.2, opacity: on ? 0.75 + 0.2 * formed : 0.16, tone: index % 3 == 0 ? .second : .main)
        }
        // The "diamond" of a real eclipse. It marks tonight's place; once your age is known it travels around.
        let diamond = -.pi / 2 + (look.age == nil ? lit * 2 * .pi : time * 0.12)
        for (size, opacity) in [(15.0, 0.1), (9.5, 0.3), (5.5, 1.0)] {
            add(diamond, 1, size: size * (1 + 0.08 * sin(time * 1.4)), opacity: opacity, tone: .bright)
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
