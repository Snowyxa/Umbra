import Foundation

/// The animation around Umbra Age on the Health page.
public enum VortexStyle: String, Codable, CaseIterable, Sendable {
    /// A whirlpool: foam spirals down a hole in the water. (Called galaxy because that's how it's saved.)
    case galaxy
    /// The twisted ring of a fusion reactor.
    case stellarator
    /// A ball of dots: a loose cloud while Umbra learns you, a smooth ball once your age is known.
    case orb
    /// Comets around your age: more orbits light up as the nights add up.
    case orbits

    public var title: String {
        switch self {
        case .galaxy: return "Vortex"
        case .stellarator: return "Stellarator"
        case .orb: return "Orb"
        case .orbits: return "Orbits"
        }
    }

    /// Looks different once your age is known.
    public var changesWithAge: Bool { self == .orb || self == .orbits }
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

    /// The part of the nights that's in, 0…1.
    public var learned: Double { age != nil ? 1 : min(1, max(0, Double(nights) / Double(nightsNeeded))) }

    /// How long the change takes when your age shows for the first time.
    public static let revealSeconds = 3.0

    /// 0 = nothing known, 1 = your age is known. Every night brings it a little closer; `sinceReveal` plays the change.
    public func formed(sinceReveal seconds: TimeInterval? = nil) -> Double {
        let learning = 0.4 * learned
        guard verdict != .calibrating else { return learning }
        guard let seconds, seconds < Self.revealSeconds else { return 1 }
        let t = max(0, seconds) / Self.revealSeconds
        return learning + (1 - learning) * t * t * (3 - 2 * t)
    }
}

/// One moment of the animation, ready to paint.
///
/// Painting hundreds of dots one by one, 30 times a second, is what made it stutter. So dots with about the same brightness
/// share a layer, and a whole layer is one stroke of paint: at most `3 × levels` of them, however many dots there are.
public struct VortexFrame: Sendable {
    public struct Dot: Equatable, Sendable {
        public var x, y, diameter: Double
    }

    /// Which of the theme's colours a dot gets, so every theme has its own mix.
    public enum Tone: Int, CaseIterable, Sendable {
        /// The theme's accent.
        case main
        /// The theme's second colour. In the orb it becomes green or amber once your age is known.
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

    /// Enough steps that a dot fades softly instead of jumping from one brightness to the next.
    public static let levels = 14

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
        case .galaxy: whirlpool(&frame, view, time)
        case .stellarator: stellarator(&frame, view, time)
        case .orb: orb(&frame, view, time, formed: formed)
        case .orbits: orbits(&frame, view, time, learned: look.learned, formed: formed)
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

        /// Nothing behind the words, and softly back around them.
        func clearing(_ x: Double, _ y: Double) -> Double {
            let dx = (x - centerX) / 100, dy = (y - centerY) / 47
            let t = min(1, max(0, ((dx * dx + dy * dy).squareRoot() - 0.95) / 0.45))
            return t * t * (3 - 2 * t)
        }

        /// `glow` 0…1 sets brightness and size.
        func paint(_ frame: inout VortexFrame, _ x: Double, _ y: Double, _ z: Double, radius: Double,
                   size: Double, glow: Double, tone: VortexFrame.Tone) {
            let point = project(x, y, z, radius: radius)
            let nearness = min(1, max(0, (point.depth + 1) / 2))   // 0 far … 1 near
            frame.add(.init(x: point.x, y: point.y, diameter: size * (0.6 + 0.6 * glow) * point.scale),
                      opacity: (0.04 + 0.96 * glow) * (0.45 + 0.55 * nearness) * clearing(point.x, point.y), tone: tone)
        }
    }

    // MARK: - Vortex

    /// A dot in one of the bands of water that spiral down. `lane` 0 is the foam on the edge of a band.
    private struct Drop { var angle, start, size: Double; var lane: Int; var tone: VortexFrame.Tone }

    private static let bands = 6, lanes = 5, dropsPerLane = 42

    private static let drops: [Drop] = {
        var random = SplitMix(seed: 7)
        var result: [Drop] = []
        for band in 0..<bands {
            for lane in 0..<lanes {
                let angle = (Double(band) + Double(lane) * 0.12) / Double(bands) * 2 * .pi
                let shift = lane % 2 == 0 ? 0 : 0.5
                let tone: VortexFrame.Tone = lane == 0 ? .bright : lane < 3 ? .main : .second
                for place in 0..<dropsPerLane {
                    let size = (lane == 0 ? 3 : 2.6) + 0.4 * random.next()
                    result.append(Drop(angle: angle, start: (Double(place) + shift) / Double(dropsPerLane), size: size, lane: lane, tone: tone))
                }
            }
        }
        return result
    }()

    private static func whirlpool(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval) {
        // Seen a bit more from above, so you look into the hole.
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.8)
        let hole = 0.36
        for drop in drops {
            // From the rim to the hole, and it turns more the closer it gets, like real water.
            let way = (drop.start + time * 0.045).truncatingRemainder(dividingBy: 1)
            let r = 1.08 * pow(hole, way)
            let angle = drop.angle + 3.4 * way + time * 0.42
            // The water sinks towards the hole, with small waves on it.
            let z = 0.2 - 0.27 * (1 / r - 0.93) + 0.02 * sin(4 * angle - time)
            let fade = min(1, way * 9) * min(1, (1 - way) * 6)
            view.paint(&frame, cos(angle) * r, sin(angle) * r, z, radius: view.wide * 0.385, size: drop.size * (0.6 + 0.4 * r),
                       glow: fade * (1 - 0.11 * Double(drop.lane)), tone: drop.tone)
        }
    }

    // MARK: - Stellarator

    /// A dot on a field line: `phi` around the ring, `theta` around the tube.
    private struct Particle { var phi, theta, size: Double; var tone: VortexFrame.Tone }

    /// 20 field lines with 60 dots each. On neat lines you see the twisted shape, loose dots are only a cloud.
    private static let particles: [Particle] = {
        var random = SplitMix(seed: 11)
        return (0..<20).flatMap { line in
            (0..<60).map { place in
                let phi = Double(place) / 60 * 2 * .pi
                return Particle(phi: phi, theta: Double(line) / 20 * 2 * .pi + 2 * iota * phi, size: 1.5 + 0.8 * random.next(),
                                tone: random.next() > 0.93 ? .bright : line % 5 < 3 ? .main : .second)
            }
        }
    }()

    /// Five field periods, like Wendelstein 7-X: the ring wobbles in and out and up and down,
    /// and its bean-shaped cross-section turns as you go around.
    private static let periods = 5.0
    /// How far a field line turns around the tube per trip around the ring (the "twist").
    private static let iota = 0.9

    private static func stellarator(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval) {
        // Seen a bit more from above: the ring is wide open, with the words in the middle.
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.8)
        let flow = time * spin * 0.9
        for particle in particles {
            let phi = particle.phi + flow
            // Following the field line: going around the ring also turns you around the tube.
            let theta = particle.theta + iota * flow * 2
            let n = periods * phi
            // The cross-section: an ellipse that turns half around per period.
            let u = 0.21 * cos(theta), v = 0.11 * sin(theta)
            let c = cos(n / 2), s = sin(n / 2)
            // A wide ring (room for the words) whose radius wobbles 5 times, and that rises and dips.
            let ring = 0.86 + 0.07 * cos(n) + u * c - v * s
            view.paint(&frame, cos(phi) * ring, sin(phi) * ring, 0.1 * sin(n) + u * s + v * c, radius: view.wide * 0.35,
                       size: particle.size, glow: 0.9, tone: particle.tone)
        }
    }

    // MARK: - Orb

    /// A place on the ball, and where the dot drifts while the ball isn't one yet.
    private struct Speck { var x, y, z, out, phase, size: Double; var tone: VortexFrame.Tone }

    private static let specks: [Speck] = {
        var random = SplitMix(seed: 23)
        let count = 850
        return (0..<count).map { index in
            // Evenly spread over the ball (a Fibonacci sphere).
            let z = 1 - 2 * (Double(index) + 0.5) / Double(count)
            let r = (1 - z * z).squareRoot(), angle = Double(index) * 2.399963
            return Speck(x: cos(angle) * r, y: sin(angle) * r, z: z, out: random.next(), phase: random.next() * 2 * .pi,
                         size: 1.2 + 1.2 * random.next(), tone: .init(random.next()))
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

    // MARK: - Orbits

    private static func orbits(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, learned: Double, formed: Double) {
        // All in one colour. Its own slope is small: the orbits are tilted themselves.
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.25)
        let count = 6, radius = view.side * 0.41
        for orbit in 0..<count {
            let isLit = Double(orbit) < (learned * Double(count)).rounded(.up)
            let lean = 0.95 + 0.12 * sin(time * 0.2 + Double(orbit))
            let around = Double(orbit) / Double(count) * 2 * .pi + time * 0.05
            let size = 1 - 0.05 * Double(orbit % 3)
            func add(_ angle: Double, dot: Double, glow: Double, tone: VortexFrame.Tone) {
                // A circle, leaned over, then turned to its own side.
                let u = cos(angle) * size, v = sin(angle) * size
                let flat = v * cos(lean), up = v * sin(lean)
                view.paint(&frame, u * cos(around) - flat * sin(around), u * sin(around) + flat * cos(around), up, radius: radius,
                           size: dot, glow: glow, tone: tone)
            }
            for index in 0..<90 {
                add(Double(index) / 90 * 2 * .pi, dot: 1.4, glow: isLit ? 0.16 + 0.1 * formed : 0.02, tone: .main)
            }
            guard isLit else { continue }
            // Two comets on every orbit, half a round apart. The tail grows once your age is known.
            let speed = (0.75 + 0.09 * Double(orbit)) * (orbit % 2 == 0 ? 1 : -1)
            let tail = 14 + Int(24 * formed)
            for comet in 0..<2 {
                let head = time * speed + Double(comet) * .pi + Double(orbit) * 1.3
                for index in 0..<tail {
                    let along = 1 - Double(index) / Double(tail)
                    add(head - Double(index) * 0.036 * (speed > 0 ? 1 : -1), dot: 1.2 + 3.4 * along, glow: 0.15 + 0.85 * along * along,
                        tone: index < 2 ? .bright : .main)
                }
            }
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
