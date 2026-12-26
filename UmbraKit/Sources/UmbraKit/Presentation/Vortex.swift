import Foundation

/// The animation around Umbra Age on the Health page.
public enum VortexStyle: String, Codable, CaseIterable, Sendable {
    /// A spiral galaxy.
    case galaxy
    /// The twisted ring of a fusion reactor.
    case stellarator
    /// A ball of dots: a loose cloud while Umbra learns you, a smooth ball once your age is known.
    case orb
    /// A turning ring of DNA: every night adds steps between the two strands.
    case helix
    /// Water: choppy while Umbra learns you, calm round waves once your age is known.
    case ripple
    /// Comets around your age: more orbits light up as the nights add up.
    case orbits
    /// A flower: a bud that opens once your age is known.
    case bloom

    public var title: String {
        switch self {
        case .galaxy: return "Vortex"
        case .stellarator: return "Stellarator"
        case .orb: return "Orb"
        case .helix: return "Helix"
        case .ripple: return "Ripple"
        case .orbits: return "Orbits"
        case .bloom: return "Bloom"
        }
    }

    /// Looks different once your age is known, with green or amber in it.
    public var changesWithAge: Bool { self != .galaxy && self != .stellarator }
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
        /// The theme's second colour. Once your age is known: green or amber (`changesWithAge`).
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
        case .helix: helix(&frame, view, time, learned: look.learned, formed: formed)
        case .ripple: ripple(&frame, view, time, formed: formed)
        case .orbits: orbits(&frame, view, time, learned: look.learned, formed: formed)
        case .bloom: bloom(&frame, view, time, learned: look.learned, formed: formed)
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
                      opacity: (0.12 + 0.88 * glow) * (0.45 + 0.55 * nearness) * clearing(point.x, point.y), tone: tone)
        }
    }

    // MARK: - Vortex

    private struct Star { var r, angle, height, size: Double; var tone: VortexFrame.Tone }

    /// 3 spiral arms plus loose dust, seeded so the picture is the same every time.
    /// The disc is thicker near the middle, like a real galaxy's bulge.
    private static let stars: [Star] = {
        var random = SplitMix(seed: 7)
        return (0..<900).map { index in
            let arm = Double(index % 3) * (2 * .pi / 3)
            let r = 0.12 + 0.88 * random.next().squareRoot()
            let spread = (random.next() - 0.5) * (index % 8 == 0 ? 1.4 : 0.32)
            let height = (random.next() - 0.5) * 0.28 * (1.1 - r)
            return Star(r: r, angle: arm + r * 4.2 + spread, height: height, size: 0.9 + 1.9 * random.next(), tone: .init(random.next()))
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
        let count = 700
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

    // MARK: - Helix

    private static func helix(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, learned: Double, formed: Double) {
        let radius = view.wide * 0.36, ring = 0.88, tube = 0.2 - 0.03 * (1 - formed)
        let strandDots = 340, steps = 63, twist = 7.0
        func add(_ phi: Double, _ theta: Double, _ out: Double, size: Double, glow: Double, tone: VortexFrame.Tone) {
            let r = ring + out * cos(theta)
            view.paint(&frame, cos(phi) * r, sin(phi) * r, out * sin(theta), radius: radius, size: size, glow: glow, tone: tone)
        }
        // It travels around the ring while the strands turn around each other.
        let travel = time * 0.1, turn = time * 0.7
        for index in 0..<strandDots {
            let phi = Double(index) / Double(strandDots) * 2 * .pi
            // Still learning: the strands shiver.
            let shiver = (1 - formed) * 0.03 * sin(Double(index) * 2.4 + time * 2)
            for strand in 0..<2 {
                add(phi + travel, twist * phi + turn + Double(strand) * .pi, tube + shiver, size: 2.4, glow: 0.6 + 0.4 * formed,
                    tone: strand == 0 ? .main : .second)
            }
        }
        for step in 0..<steps where Double(step) < learned * Double(steps) {
            let phi = Double(step) / Double(steps) * 2 * .pi
            for place in -2...2 {
                add(phi + travel, twist * phi + turn, tube * Double(place) / 3, size: 1.7, glow: 0.35 + 0.5 * formed, tone: .bright)
            }
        }
    }

    // MARK: - Ripple

    private static func ripple(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, formed: Double) {
        for ring in 4...20 {
            let r = Double(ring) / 20, count = ring * 5
            for index in 0..<count {
                let angle = (Double(index) + (ring % 2 == 0 ? 0.5 : 0)) / Double(count) * 2 * .pi
                let x = cos(angle) * r, y = sin(angle) * r
                // Round waves from the middle outwards, against small waves from everywhere.
                let round = sin(11 * r - time * 1.7)
                let choppy = 0.5 * sin(7 * x + time * 1.5) + 0.5 * sin(9 * y - 5 * x + time * 1.1)
                let wave = round * formed + choppy * (1 - formed)
                let crest = 0.5 + 0.5 * wave
                view.paint(&frame, x, y, (0.05 + 0.08 * formed) * wave, radius: view.wide * 0.41, size: 1.4 + 1.6 * crest,
                           glow: (0.2 + 0.8 * crest * crest) * (0.6 + 0.4 * formed),
                           tone: crest > 0.95 ? .bright : crest > 0.55 ? .second : .main)
            }
        }
    }

    // MARK: - Orbits

    private static func orbits(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, learned: Double, formed: Double) {
        // Its own slope is small: the orbits are tilted themselves.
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
                        tone: index < 2 ? .bright : (orbit + comet) % 2 == 0 ? .main : .second)
                }
            }
        }
    }

    // MARK: - Bloom

    private static func bloom(_ frame: inout VortexFrame, _ view: View, _ time: TimeInterval, learned: Double, formed: Double) {
        let view = View(centerX: view.centerX, centerY: view.centerY, side: view.side, wide: view.wide, tilt: view.tilt * 0.4)
        let radius = view.side * 0.34, petals = 8
        for layer in 0..<3 {
            let length = [0.86, 0.62, 0.4][layer] * (0.3 + 0.7 * formed)
            // How far the petals stand up: a bud, then open. Open it keeps breathing, the inner petals a bit later.
            let lift = 1.15 - 0.95 * formed + 0.17 * Double(layer) + (0.05 + 0.12 * formed) * sin(time * 0.9 - 0.7 * Double(layer))
            for petal in 0..<petals {
                let middle = (Double(petal) + (layer == 1 ? 0.5 : 0)) / Double(petals) * 2 * .pi + time * 0.12
                let isLit = Double(layer * petals + petal) < learned * Double(3 * petals)
                func add(_ along: Double, _ side: Double, size: Double, glow: Double, tone: VortexFrame.Tone) {
                    // Curls outwards towards the tip.
                    let bend = lift * (1 - 0.45 * along)
                    let r = 0.34 + length * along * cos(bend), z = length * along * sin(bend) - 0.15
                    let angle = middle + side * 0.42 * sin(.pi * pow(along, 0.8)) / (0.6 + r * 0.7)
                    view.paint(&frame, cos(angle) * r, sin(angle) * r, z, radius: radius, size: size,
                               glow: isLit ? glow * (0.75 + 0.25 * formed) : 0.08, tone: tone)
                }
                for index in 0...20 {
                    let along = Double(index) / 20
                    add(along, 1, size: 2.1, glow: 0.6 + 0.4 * along, tone: layer == 1 ? .second : .main)
                    add(along, -1, size: 2.1, glow: 0.6 + 0.4 * along, tone: layer == 1 ? .second : .main)
                    if index % 3 == 2 { add(along, 0, size: 1.6, glow: 0.5, tone: index == 20 ? .bright : .second) }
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
