import Foundation

/// The path of Umbra's little shadow on the Profile page.
///
/// Big picture: it flies along a smooth curve (a Catmull-Rom spline) through random waypoints.
/// It mostly drifts calmly and stops to talk. Now and then it does a trick: a loop, a spin,
/// a hop, a zigzag, a figure eight or a half orbit around the logo. It always flies around
/// the logo, never behind it, so it never disappears.
/// Every point is kept inside `bounds`, so it never slips under the header and disappears.
/// The same seed always gives the same flight, which makes it testable.
public final class ShadowFlight {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    /// Where the shadow is at one moment.
    public struct Pose: Equatable, Sendable {
        public var position: Point
        /// Lean (into the direction it flies) plus any spin, in degrees.
        public var angle: Double
        /// While it hovers in place: which hover this is (0, 1, 2…), to pick what it says.
        public var hoverNumber: Int? = nil
        /// Size (1 = normal): it breathes while it floats and squashes on hops and spins.
        public var scale: Double = 1
        /// Looking left (it turns to face where it flies).
        public var facingLeft = false
    }

    /// One piece of the flight, from one waypoint to the next.
    private struct Segment {
        var start: Double
        var duration: Double
        var spins: Double  // full turns during this piece (0 = none)
        var hoverNumber: Int?
        /// Starts from standing still (right after a hover), so it speeds up gently.
        var easeIn = false
        /// How it floats while hovering: 0 bob, 1 wiggle, 2 nod, 3 bounce.
        var style = 0
        /// A hop: squash and stretch along the way.
        var hop = false
        /// Which way it looks when it isn't moving sideways.
        var facing = false
    }

    public let width: Double
    public let height: Double
    /// Distance kept from every edge (half the shadow's size plus a little room).
    public let margin: Double
    public let logoCenter: Point
    public let logoSize: Double
    /// Flying speed in points per second.
    public let speed: Double

    private var random: SeededRandom
    private var waypoints: [Point] = []
    /// For each waypoint: how the shadow gets there (hover time, spins).
    private var arrivals: [(hover: Double?, spins: Double, style: Int, hop: Bool)] = []
    private var segments: [Segment] = []
    private var hovers = 0
    private var facingLeft = false
    /// Nothing flies closer than this to the logo's middle.
    public var keepOut: Double { logoSize * 0.66 }

    public init(width: Double, height: Double, margin: Double = 22,
                logoCenter: Point, logoSize: Double, speed: Double = 72, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.width = max(width, margin * 2 + 1)
        self.height = max(height, margin * 2 + 1)
        self.margin = margin
        self.logoCenter = logoCenter
        self.logoSize = logoSize
        self.speed = speed
        random = SeededRandom(seed: seed)
        // Start to the left of the logo; the spline needs one point behind the start.
        let first = clamp(Point(x: logoCenter.x - logoSize * 1.0, y: logoCenter.y - logoSize * 0.2))
        waypoints = [first, first]
        arrivals = [(nil, 0, 0, false), (nil, 0, 0, false)]
    }

    /// The shadow's pose `seconds` after the flight started.
    public func pose(at seconds: Double) -> Pose {
        let time = max(0, seconds)
        while (segments.last.map { $0.start + $0.duration } ?? 0) <= time { extend() }
        // Find the piece we're in (segments are in time order).
        var low = 0, high = segments.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if segments[mid].start <= time { low = mid } else { high = mid - 1 }
        }
        let segment = segments[low]
        let linear = (time - segment.start) / segment.duration
        // After a hover: 2t² − t³ starts at zero speed and ends at normal speed.
        let t = segment.easeIn ? 2 * linear * linear - linear * linear * linear : linear
        // Segment i runs from waypoint i+1 to i+2 (waypoint 0 is the extra point behind the start).
        let p0 = waypoints[low], p1 = waypoints[low + 1], p2 = waypoints[low + 2], p3 = waypoints[low + 3]
        let hovering = segment.hoverNumber != nil
        // Hovering: stay on the spot (the float below keeps it alive).
        let position = hovering ? p1 : avoid(clamp(Self.catmullRom(p0, p1, p2, p3, t)))
        let velocity = Self.catmullRomVelocity(p0, p1, p2, p3, t)
        // Lean into the curve: more sideways speed, more tilt (max 16°).
        var angle = hovering ? 0 : max(-16, min(16, velocity.x / segment.duration / 14))
        angle += segment.spins * 360 * Self.smoothstep(t)
        var scale = 1.0
        var bob = sin(time * 2.2) * 2
        if hovering {
            let local = time - segment.start
            switch segment.style {
            case 1: angle += 9 * sin(local * 7) * exp(-local * 0.6)         // a happy wiggle that settles
            case 2: angle += 7 * sin(local * 2.4)                            // slow nodding
            case 3: bob = -abs(sin(local * 3.4)) * 6                         // little bounces
            default: bob = sin(time * 2.6) * 4                               // calm float
            }
            scale = 1 + 0.04 * sin(time * 3.1)                               // breathing
        }
        if segment.spins != 0 { scale *= 1 - 0.12 * sin(.pi * t) }          // tucks in mid-spin
        if segment.hop { scale *= 1 + 0.1 * sin(2 * .pi * t) }               // stretch up, squash down
        let facing = hovering ? segment.facing : velocity.x < -0.5 ? true : velocity.x > 0.5 ? false : segment.facing
        return Pose(position: clamp(Point(x: position.x, y: position.y + bob)), angle: angle,
                    hoverNumber: segment.hoverNumber, scale: scale, facingLeft: facing)
    }

    // MARK: Building the flight

    /// Adds the next move. Mostly calm: hovering to talk and slow drifts, with a trick now and then.
    private func extend() {
        let roll = random.double(in: 0...1)
        let current = waypoints[waypoints.count - 1]
        if roll < 0.34 {
            // Stop, float on the spot and say something.
            add(current, hover: random.double(in: 3.2...4.6), style: Int(random.double(in: 0...3.99)))
        } else if roll < 0.48 {
            // A short, slow drift to somewhere near.
            go(to: Point(x: current.x + random.double(in: -70...70), y: current.y + random.double(in: -40...40)))
        } else if roll < 0.56 {
            // Half an orbit around the logo, well outside it.
            let radius = keepOut * 1.3
            let start = atan2(current.y - logoCenter.y, current.x - logoCenter.x)
            let direction: Double = random.double(in: 0...1) < 0.5 ? 1 : -1
            go(to: Point(x: logoCenter.x + cos(start) * radius, y: logoCenter.y + sin(start) * radius))
            for step in 1...5 {
                let angle = start + direction * Double(step) * .pi / 5
                add(Point(x: logoCenter.x + cos(angle) * radius, y: logoCenter.y + sin(angle) * radius))
            }
        } else if roll < 0.64 {
            // A loop-the-loop near where it is (moved off the logo if it would touch it).
            let radius = random.double(in: 20...32)
            var centre = Point(x: current.x + random.double(in: -40...40), y: current.y + random.double(in: -25...25))
            centre = pushedOut(centre, by: keepOut + radius + 6)
            centre = clamp(centre, extra: radius)
            let clockwise = random.double(in: 0...1) < 0.5
            let startAngle = atan2(current.y - centre.y, current.x - centre.x)
            for step in 1...6 {
                let angle = startAngle + (clockwise ? 1 : -1) * Double(step) * .pi / 3
                add(Point(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius))
            }
        } else if roll < 0.71 {
            // A spin on the way to the next spot.
            go(to: randomPoint(), spins: random.double(in: 0...1) < 0.5 ? 1 : -1)
        } else if roll < 0.78 {
            // Two little hops sideways.
            let step = current.x < logoCenter.x ? -34.0 : 34.0   // away from the logo
            for n in 1...2 {
                let x = current.x + step * Double(n)
                add(Point(x: x - step / 2, y: current.y - 26), hop: true)
                add(Point(x: x, y: current.y), hop: true)
            }
        } else if roll < 0.85 {
            // A zigzag.
            let step = current.x < logoCenter.x ? -26.0 : 26.0   // away from the logo
            for n in 1...4 { add(Point(x: current.x + step * Double(n), y: current.y + (n % 2 == 0 ? -14 : 14))) }
        } else if roll < 0.91 {
            // A small figure eight.
            let r = 18.0
            let centre = clamp(pushedOut(current, by: keepOut + r * 2 + 6), extra: r * 2)
            for step in 1...8 {
                let a = Double(step) / 8 * 2 * .pi
                add(Point(x: centre.x + sin(a) * r * 1.6, y: centre.y + sin(2 * a) * r * 0.7))
            }
        } else {
            go(to: randomPoint())
        }
    }

    /// Flies to `point`, going round the logo (not through it) if the logo is in the way.
    private func go(to point: Point, spins: Double = 0) {
        let from = waypoints[waypoints.count - 1]
        let to = pushedOut(point, by: keepOut * 1.15)
        // Closest the straight line comes to the logo's middle.
        let dx = to.x - from.x, dy = to.y - from.y
        let length2 = max(dx * dx + dy * dy, 0.0001)
        let t = max(0, min(1, ((logoCenter.x - from.x) * dx + (logoCenter.y - from.y) * dy) / length2))
        let closest = Point(x: from.x + dx * t, y: from.y + dy * t)
        if hypot(closest.x - logoCenter.x, closest.y - logoCenter.y) < keepOut * 1.2 {
            // Detour: a point beside the logo, on the side the line was already passing.
            var nx = -dy, ny = dx
            let norm = max(hypot(nx, ny), 0.0001); nx /= norm; ny /= norm
            if (closest.x - logoCenter.x) * nx + (closest.y - logoCenter.y) * ny < 0 { nx = -nx; ny = -ny }
            add(Point(x: logoCenter.x + nx * keepOut * 1.45, y: logoCenter.y + ny * keepOut * 1.45))
        }
        add(to, spins: spins)
    }

    /// `point`, moved straight out from the logo's middle until it's at least `distance` away.
    private func pushedOut(_ point: Point, by distance: Double) -> Point {
        let dx = point.x - logoCenter.x, dy = point.y - logoCenter.y
        let d = hypot(dx, dy)
        guard d < distance else { return point }
        let (ux, uy) = d < 0.001 ? (-1.0, 0.0) : (dx / d, dy / d)
        return Point(x: logoCenter.x + ux * distance, y: logoCenter.y + uy * distance)
    }

    /// The final safety net: a position that dipped inside the keep-out circle slides along its edge.
    private func avoid(_ point: Point) -> Point {
        clamp(pushedOut(point, by: keepOut))
    }

    /// A random spot in the area, outside the logo when there is room.
    private func randomPoint() -> Point {
        var point = Point(x: logoCenter.x, y: logoCenter.y)
        for _ in 0..<8 {
            point = Point(x: random.double(in: margin...(width - margin)), y: random.double(in: margin...(height - margin)))
            if hypot(point.x - logoCenter.x, point.y - logoCenter.y) > keepOut * 1.2 { break }
        }
        return point
    }

    private func add(_ point: Point, hover: Double? = nil, spins: Double = 0, style: Int = 0, hop: Bool = false) {
        waypoints.append(clamp(point))
        arrivals.append((hover, spins, style, hop))
        // The spline needs one waypoint past the end, so a piece is only known once the
        // waypoint after it exists: piece k runs from waypoint k+1 to k+2.
        guard waypoints.count >= 4 else { return }
        let a = waypoints[waypoints.count - 3], b = waypoints[waypoints.count - 2]
        let arrival = arrivals[arrivals.count - 2]
        let distance = hypot(b.x - a.x, b.y - a.y)
        // A spin needs a moment to look good, so spinning pieces are never shorter than 0.9 s.
        let duration = arrival.hover ?? max(arrival.spins == 0 ? 0.3 : 0.9, distance / speed)
        let start = segments.last.map { $0.start + $0.duration } ?? 0
        var hoverNumber: Int?
        if arrival.hover != nil {
            hoverNumber = hovers
            hovers += 1
        }
        let afterHover = segments.last?.hoverNumber != nil
        if b.x < a.x - 0.5 { facingLeft = true } else if b.x > a.x + 0.5 { facingLeft = false }
        segments.append(Segment(start: start, duration: duration, spins: arrival.spins, hoverNumber: hoverNumber,
                                easeIn: afterHover, style: arrival.style, hop: arrival.hop, facing: facingLeft))
    }

    // MARK: Maths

    func clamp(_ point: Point, extra: Double = 0) -> Point {
        let inset = margin + extra
        return Point(x: min(max(point.x, inset), max(inset, width - inset)),
                     y: min(max(point.y, inset), max(inset, height - inset)))
    }

    /// The point a fraction `t` (0...1) along the smooth curve from p1 to p2.
    static func catmullRom(_ p0: Point, _ p1: Point, _ p2: Point, _ p3: Point, _ t: Double) -> Point {
        func axis(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            let t2 = t * t, t3 = t2 * t
            return 0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (-a + 3 * b - 3 * c + d) * t3)
        }
        return Point(x: axis(p0.x, p1.x, p2.x, p3.x), y: axis(p0.y, p1.y, p2.y, p3.y))
    }

    /// How fast the curve moves at `t` (change per unit of t).
    static func catmullRomVelocity(_ p0: Point, _ p1: Point, _ p2: Point, _ p3: Point, _ t: Double) -> Point {
        func axis(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
            0.5 * ((-a + c) + 2 * (2 * a - 5 * b + 4 * c - d) * t + 3 * (-a + 3 * b - 3 * c + d) * t * t)
        }
        return Point(x: axis(p0.x, p1.x, p2.x, p3.x), y: axis(p0.y, p1.y, p2.y, p3.y))
    }

    static func smoothstep(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        return x * x * (3 - 2 * x)
    }
}
