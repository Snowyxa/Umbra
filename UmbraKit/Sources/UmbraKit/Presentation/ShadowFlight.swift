import Foundation

/// The path of Umbra's little shadow on the Profile page.
///
/// Big picture: it flies along a smooth curve (a Catmull-Rom spline) through random waypoints.
/// Now and then it does a trick: a loop, a spin, or a dive straight through the middle of the U.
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
    }

    /// One piece of the flight, from one waypoint to the next.
    private struct Segment {
        var start: Double
        var duration: Double
        var spins: Double  // full turns during this piece (0 = none)
        var hoverNumber: Int?
        /// Starts from standing still (right after a hover), so it speeds up gently.
        var easeIn = false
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
    private var arrivals: [(hover: Double?, spins: Double)] = []
    private var segments: [Segment] = []
    private var hovers = 0

    public init(width: Double, height: Double, margin: Double = 22,
                logoCenter: Point, logoSize: Double, speed: Double = 105, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.width = max(width, margin * 2 + 1)
        self.height = max(height, margin * 2 + 1)
        self.margin = margin
        self.logoCenter = logoCenter
        self.logoSize = logoSize
        self.speed = speed
        random = SeededRandom(seed: seed)
        // Start to the left of the logo; the spline needs one point behind the start.
        let first = clamp(Point(x: logoCenter.x - logoSize * 0.9, y: logoCenter.y - logoSize * 0.2))
        waypoints = [first, first]
        arrivals = [(nil, 0), (nil, 0)]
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
        // Hovering: stay on the spot (the bob below makes it float).
        let position = segment.hoverNumber != nil ? p1 : clamp(Self.catmullRom(p0, p1, p2, p3, t))
        let velocity = Self.catmullRomVelocity(p0, p1, p2, p3, t)
        // Lean into the curve: more sideways speed, more tilt (max 18°).
        let lean = segment.hoverNumber != nil ? 0 : max(-18, min(18, velocity.x / segment.duration / 14))
        let spin = segment.spins * 360 * Self.smoothstep(t)
        // A gentle bob so it never looks frozen: floating on the spot while it hovers.
        let bob = sin(time * 2.6) * (segment.hoverNumber != nil ? 4 : 2.5)
        return Pose(position: clamp(Point(x: position.x, y: position.y + bob)), angle: lean + spin,
                    hoverNumber: segment.hoverNumber)
    }

    // MARK: Building the flight

    /// Adds the next move: a curve to a random spot, a loop, a spin, a dive through the U or a hover.
    private func extend() {
        let roll = random.double(in: 0...1)
        let current = waypoints[waypoints.count - 1]
        if roll < 0.22 {
            // Through the U: above it, the middle, below it (or the other way round).
            let above = Point(x: logoCenter.x + random.double(in: -4...4), y: logoCenter.y - logoSize * 0.62)
            let below = Point(x: logoCenter.x + random.double(in: -4...4), y: logoCenter.y + logoSize * 0.62)
            let middle = Point(x: logoCenter.x, y: logoCenter.y)
            let path = random.double(in: 0...1) < 0.5 ? [above, middle, below] : [below, middle, above]
            path.forEach { add($0) }
        } else if roll < 0.40 {
            // A loop-the-loop around a nearby spot.
            let radius = random.double(in: 22...38)
            let centre = clamp(Point(x: current.x + random.double(in: -50...50), y: current.y + random.double(in: -30...30)),
                               extra: radius)
            let clockwise = random.double(in: 0...1) < 0.5
            let startAngle = atan2(current.y - centre.y, current.x - centre.x)
            for step in 1...6 {
                let angle = startAngle + (clockwise ? 1 : -1) * Double(step) * .pi / 3
                add(Point(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius))
            }
        } else if roll < 0.52 {
            // A spin on the way to the next spot.
            add(randomPoint(), spins: random.double(in: 0...1) < 0.5 ? 1 : -1)
        } else if roll < 0.74 {
            // Stop, float on the spot and say something.
            add(current, hover: random.double(in: 2.8...4.0))
        } else {
            add(randomPoint())
        }
    }

    private func randomPoint() -> Point {
        Point(x: random.double(in: margin...(width - margin)), y: random.double(in: margin...(height - margin)))
    }

    private func add(_ point: Point, hover: Double? = nil, spins: Double = 0) {
        waypoints.append(clamp(point))
        arrivals.append((hover, spins))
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
        segments.append(Segment(start: start, duration: duration, spins: arrival.spins, hoverNumber: hoverNumber, easeIn: afterHover))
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
