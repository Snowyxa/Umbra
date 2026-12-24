import Foundation

/// The path of Umbra's cat on the Profile page: she flies laps around the logo and its name, never into them.
///
/// Big picture: two rounded rectangles lie around the logo, a tight one and a wide one. She flies along them and
/// weaves in and out between the two, so there is no spot where she could touch the logo. On the way she does
/// flips and twirls. Beside the logo she stops, floats upright and says a word.
/// The same seed always gives the same flight, which makes it testable.
public final class CatFlight {
    public struct Point: Equatable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    public enum Move: Equatable, Sendable {
        /// Swimming through the air.
        case glide
        /// Rolled up, turning head over heels.
        case flip
        /// Floating on the spot and talking.
        case hover
    }

    /// Where the cat is at one moment.
    public struct Pose: Equatable, Sendable {
        public var position: Point
        /// Degrees, clockwise: her nose follows the path, plus any flip.
        public var angle: Double
        /// How wide she is drawn: 1 looks right, -1 looks left, in between she is turning round.
        public var turn: Double
        public var move: Move
        /// How many stops she made before this moment, to pick what she says.
        public var stops: Int
    }

    /// One piece of the flight. `from` and `to` are distances along the lap, in points.
    private struct Segment {
        var start: Double
        var duration: Double
        var move: Move
        var from: Double, to: Double
        /// 0 = close to the logo, 1 = out at the edge.
        var outFrom: Double, outTo: Double
        var flips = 0.0
        var twirls = 0.0
        /// Speeds up gently after a stop, slows down before one.
        var easeIn = false, easeOut = false
        /// 1 = clockwise, and the way she went before this piece.
        var direction: Double, before: Double
        var stops: Int
    }

    public let width: Double
    public let height: Double
    /// Half of the cat plus a little room.
    private let half: Double
    private let center: Point
    private let tight: (x: Double, y: Double)
    private let wide: (x: Double, y: Double)
    private let speed: Double
    /// Distance flown at each of the angles around the lap, so she keeps the same speed in the corners.
    private var lap: [Double] = [0]
    private var random: SeededRandom
    private var segments: [Segment] = []
    private var along = 0.0
    private var out = 0.75
    private var direction = 1.0
    private var stops = 0

    /// - Parameters:
    ///   - logoWidth: the logo with its name, in the middle of the area. She stays out of this box.
    ///   - cat: how much room she takes.
    public init(width: Double, height: Double, logoWidth: Double, logoHeight: Double, cat: Double = 52,
                speed: Double = 78, seed: UInt64 = .random(in: 0...UInt64.max)) {
        self.width = width
        self.height = height
        self.speed = speed
        half = cat / 2
        center = Point(x: width / 2, y: height / 2)
        wide = (max(1, width / 2 - cat / 2), max(1, height / 2 - cat / 2))
        // A rounded corner cuts inside the box a little; 10% makes up for that.
        tight = (min(wide.x, (logoWidth + cat) / 2 * 1.1), min(wide.y, (logoHeight + cat) / 2 * 1.1))
        random = SeededRandom(seed: seed)

        var last = point(angle: 0, out: 0.3)
        for step in 1...Self.steps {
            let next = point(angle: 2 * .pi * Double(step) / Double(Self.steps), out: 0.3)
            lap.append(lap[step - 1] + hypot(next.x - last.x, next.y - last.y))
            last = next
        }
        // She starts beside the logo and says hello.
        along = distance(at: .pi + 0.35)
        stop()
    }

    /// Her pose `seconds` after the flight started.
    public func pose(at seconds: Double) -> Pose {
        let time = max(0, seconds)
        while (segments.last.map { $0.start + $0.duration } ?? 0) <= time { extend() }
        // Find the piece we're in (they are in time order).
        var low = 0, high = segments.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if segments[middle].start <= time { low = middle } else { high = middle - 1 }
        }
        let piece = segments[low]
        let t = (time - piece.start) / piece.duration
        let k: Double
        if piece.easeIn { k = Self.speedUp(t) } else if piece.easeOut { k = 1 - Self.speedUp(1 - t) } else { k = t }
        let smooth = t * t * (3 - 2 * t)

        let angle = self.angle(at: piece.from + (piece.to - piece.from) * k)
        let out = piece.outFrom + (piece.outTo - piece.outFrom) * smooth
        let spot = point(angle: angle, out: out)

        // Looks where she flies. Above the logo that's right when clockwise, below it left.
        let local = time - piece.start
        let way = piece.before + (piece.direction - piece.before) * min(1, local / 0.7)
        var turn = min(1, max(-1, -way * sin(angle) / 0.15))

        var tilt = 0.0
        if piece.move == .hover {
            tilt = 5 * sin(local * 2.4) * min(1, local * 2, (piece.duration - local) * 2)
        } else {
            // Nose up when climbing, down when diving.
            let ahead = point(angle: angle + 0.01, out: out)
            let step = max(hypot(ahead.x - spot.x, ahead.y - spot.y), 0.000001)
            let gently = min(1, piece.easeIn ? t * 4 : 1, piece.easeOut ? (1 - t) * 4 : 1)
            tilt = 32 * (ahead.y - spot.y) / step * piece.direction * turn * gently
        }
        tilt += piece.flips * 360 * smooth
        turn *= cos(2 * .pi * piece.twirls * smooth)

        return Pose(position: Point(x: spot.x, y: spot.y + 2 * sin(time * 2.2)), angle: tilt, turn: turn, move: piece.move, stops: piece.stops)
    }

    /// From standing still (slope 0) to normal speed (slope 1).
    private static func speedUp(_ t: Double) -> Double { 2 * t * t - t * t * t }

    // MARK: Building the flight

    private func add(_ move: Move, distance: Double, duration: Double, out next: Double, flips: Double = 0, twirls: Double = 0,
                     easeIn: Bool = false, easeOut: Bool = false) {
        let start = segments.last.map { $0.start + $0.duration } ?? 0
        let to = along + direction * distance
        segments.append(Segment(start: start, duration: duration, move: move, from: along, to: to, outFrom: out, outTo: next,
                                flips: flips, twirls: twirls, easeIn: easeIn, easeOut: easeOut,
                                direction: direction, before: segments.last?.direction ?? direction, stops: stops))
        along = to
        out = next
    }

    private func stop() {
        add(.hover, distance: 0, duration: random.double(in: 2.4...3.2), out: out)
        stops += 1
    }

    private func chance(_ share: Double) -> Bool { random.double(in: 0...1) < share }

    /// From one stop to the next: a few pieces with at least one trick, then on to a spot beside the logo.
    private func extend() {
        direction = chance(0.5) ? 1 : -1
        let moves = 3 + Int(random.double(in: 0...2.99))
        for index in 0..<moves {
            let next = random.double(in: 0.1...0.9)
            let isTrick = index == 1 || index > 1 && chance(0.35)
            if isTrick, chance(0.75) {
                // Forwards or backwards, and now and then twice.
                let flips = (chance(0.5) ? 1.0 : -1.0) * (chance(0.2) ? 2 : 1)
                let distance = abs(flips) > 1 ? 150.0 : 110
                add(.flip, distance: distance, duration: distance / speed, out: next, flips: flips)
            } else {
                let distance = isTrick ? 100 : random.double(in: 80...150)
                add(.glide, distance: distance, duration: distance / speed, out: next, twirls: isTrick ? 1 : 0, easeIn: index == 0)
            }
        }
        // Left or right of the logo, a bit above its middle: there's room for a word there.
        let lift = random.double(in: 0.25...0.5)
        let goal = distance(at: chance(0.5) ? -lift : .pi + lift)
        var left = (goal - along) * direction
        left -= (left / lap[Self.steps]).rounded(.down) * lap[Self.steps]
        if left < 70 { left += lap[Self.steps] }
        while left > 220 {
            add(.glide, distance: 110, duration: 110 / speed, out: random.double(in: 0.1...0.9))
            left -= 110
        }
        add(.glide, distance: left, duration: left / speed, out: 0.75, easeOut: true)
        stop()
    }

    // MARK: The lap

    private static let steps = 720

    /// Distance from the middle to a rounded rectangle, in the direction of `angle`.
    private static func reach(_ angle: Double, _ size: (x: Double, y: Double)) -> Double {
        pow(pow(abs(cos(angle)) / size.x, 6) + pow(abs(sin(angle)) / size.y, 6), -1.0 / 6)
    }

    private func point(angle: Double, out: Double) -> Point {
        let near = Self.reach(angle, tight)
        let far = max(near, Self.reach(angle, wide))
        let radius = near + (far - near) * out
        return Point(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }

    /// The angle after flying `distance` along the lap (more than one lap keeps counting).
    private func angle(at distance: Double) -> Double {
        let length = lap[Self.steps]
        let laps = (distance / length).rounded(.down)
        let rest = distance - laps * length
        var low = 0, high = Self.steps
        while low < high - 1 {
            let middle = (low + high) / 2
            if lap[middle] <= rest { low = middle } else { high = middle }
        }
        let share = (rest - lap[low]) / max(lap[low + 1] - lap[low], 0.000001)
        return 2 * .pi * (laps + (Double(low) + share) / Double(Self.steps))
    }

    private func distance(at angle: Double) -> Double {
        let turns = angle / (2 * .pi)
        let laps = turns.rounded(.down)
        let position = (turns - laps) * Double(Self.steps)
        let index = min(Int(position), Self.steps - 1)
        return laps * lap[Self.steps] + lap[index] + (lap[index + 1] - lap[index]) * (position - Double(index))
    }
}
