import Foundation

/// The moving figure that shows an exercise or a stretch: a few poses, and everything in between.
///
/// The poses are in `FigureLibrary`. This file reads them and works out where every joint is at a moment in time;
/// the screen only draws the result. `scripts/draw_figures.py` has the same maths.
public struct Figure: Equatable, Sendable {
    public struct Point: Equatable, Sendable {
        public var x, y: Double
        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    /// An arm or a leg: where it starts, the elbow or knee, the hand or ankle.
    public struct Limb: Equatable, Sendable {
        public let root, joint, end: Point
    }

    /// Everything the screen draws, at one moment. `near` is the side closest to you.
    public struct Joints: Equatable, Sendable {
        public let nearArm, farArm, nearLeg, farLeg: Limb
        public let nearToe, farToe: Point
        /// The back runs from the hips to the shoulders; `back` is where it bends.
        public let hips, back, shoulders, head: Point

        /// Along the back, from the hips (0) to the shoulders (1).
        public func spine(_ t: Double) -> Point {
            func along(_ from: Double, _ middle: Double, _ to: Double) -> Double {
                let control = 2 * middle - (from + to) / 2
                let stay = 1 - t
                return stay * stay * from + 2 * t * stay * control + t * t * to
            }
            return Point(x: along(hips.x, back.x, shoulders.x), y: along(hips.y, back.y, shoulders.y))
        }

        public func point(_ anchor: Anchor) -> Point {
            switch anchor {
            case .at(let point): return point
            case .nearHand: return nearArm.end
            case .farHand: return farArm.end
            case .nearFoot: return nearLeg.end
            case .nearKnee: return nearLeg.joint
            case .hips: return hips
            }
        }
    }

    /// What a prop is fixed to: a spot in the room or a part of the body.
    public enum Anchor: Equatable, Sendable {
        case at(Point), nearHand, farHand, nearFoot, nearKnee, hips
    }

    public enum Prop: Equatable, Sendable {
        case bench(from: Double, to: Double, height: Double)
        case box(from: Double, to: Double, height: Double)
        case wall(x: Double)
        case post(x: Double)
        /// A bar seen from its end.
        case bar(Point)
        /// A bar seen from the side.
        case rail(from: Double, to: Double, height: Double)
        case band(Anchor, Anchor)
        case pole(Anchor, Anchor)
        case dumbbell(Anchor), kettlebell(Anchor), ball(Anchor), plate(Anchor), trapBar(Anchor)

        /// Held things are drawn over the body, the rest behind it.
        public var isHeld: Bool {
            switch self {
            case .bench, .box, .wall, .post, .bar, .rail: return false
            case .band, .pole, .dumbbell, .kettlebell, .ball, .plate, .trapBar: return true
            }
        }

        /// Walls, boxes and benches: the room around you.
        public var isRoom: Bool {
            switch self {
            case .bench, .box, .wall, .post: return true
            default: return false
            }
        }
    }

    /// Seen from the front instead of from the right.
    public let isFront: Bool
    /// Lying on a mat, seen from above: there is no floor line.
    public let isOnMat: Bool
    /// After the last pose comes the first one, instead of going back the same way.
    public let loops: Bool
    public let props: [Prop]
    let poses: [Pose]
    /// The square that fits every pose: its left and bottom edge, its size and the top of the head.
    public let left, bottom, size, top: Double

    /// The figure of an exercise or stretch.
    public static func named(_ id: String) -> Figure? { FigureLibrary.figures[id] }

    // MARK: Moving

    /// The joints after a number of seconds, over and over. `hold` is how long it stays in the last pose.
    public func joints(at time: Double, hold: Double? = nil) -> Joints {
        let round = steps(hold: hold)
        let total = round.reduce(0) { $0 + $1.seconds }
        guard total > 0, time.isFinite else { return joints(poses[0]) }
        var rest = time.truncatingRemainder(dividingBy: total)
        if rest < 0 { rest += total }
        for step in round {
            if rest <= step.seconds {
                let part = step.seconds > 0 ? rest / step.seconds : 1
                let soft = part * part * (3 - 2 * part)
                // In a loop it never comes to a full stop between two poses.
                return joints(poses[step.from].mixed(with: poses[step.to], loops ? (part + soft) / 2 : soft))
            }
            rest -= step.seconds
        }
        return joints(poses[0])
    }

    /// One pose that says it all, for lists and when nothing may move: the deepest one.
    public var still: Joints { joints(poses[loops ? poses.count / 2 : poses.count - 1]) }

    /// How long one round takes.
    public func duration(hold: Double? = nil) -> Double { steps(hold: hold).reduce(0) { $0 + $1.seconds } }

    private struct Step { let from, to: Int, seconds: Double }

    private func steps(hold: Double?) -> [Step] {
        let last = poses.count - 1
        guard last > 0 else { return [Step(from: 0, to: 0, seconds: max(1, hold ?? 1))] }
        var round = (1...last).map { Step(from: $0 - 1, to: $0, seconds: poses[$0].seconds) }
        if loops { return round + [Step(from: last, to: 0, seconds: poses[0].seconds)] }
        // Quick hops don't wait; everything else rests a moment at both ends.
        let rest = poses[1].seconds >= 0.6 ? 0.3 : 0
        round.append(Step(from: last, to: last, seconds: hold ?? rest))
        round += (1...last).reversed().map { Step(from: $0, to: $0 - 1, seconds: poses[$0].seconds) }
        round.append(Step(from: 0, to: 0, seconds: rest))
        return steps
    }

    // MARK: Joints

    /// The lengths of the body, for someone 1.8 high.
    private enum Body {
        static let thigh = 0.44, shin = 0.42, back = 0.50, upperArm = 0.29, forearm = 0.27, foot = 0.17
        static let shoulder = 0.17, hip = 0.09, neck = 0.25
    }

    /// One pose as it is written down: a letter and its numbers.
    struct Pose: Equatable, Sendable {
        var values: [Character: [Double]] = ["t": [0], "n": [0], "c": [0], "f": [0], "g": [0]]
        var seconds = 0.9

        func number(_ key: Character) -> Double { values[key]?.first ?? 0 }
        func point(_ key: Character) -> Point? {
            guard let pair = values[key], pair.count == 2 else { return nil }
            return Point(x: pair[0], y: pair[1])
        }

        func mixed(with other: Pose, _ part: Double) -> Pose {
            var result = self
            result.values = [:]
            for (key, from) in values {
                guard let to = other.values[key], to.count == from.count else { continue }
                result.values[key] = zip(from, to).map { $0 + ($1 - $0) * part }
            }
            return result
        }

        /// The shoulder on the near (1) or far (-1) side.
        func shoulder(_ side: Double, front: Bool) -> Point {
            let hips = point("h") ?? Point(x: 0, y: 0.93)
            let turned = Figure.rotate(front ? side * Body.shoulder : 0, Body.back, number("t"))
            return Point(x: hips.x + turned.x, y: hips.y + turned.y)
        }
    }

    private static func rotate(_ x: Double, _ y: Double, _ degrees: Double) -> Point {
        let angle = degrees * .pi / 180
        return Point(x: x * cos(angle) + y * sin(angle), y: y * cos(angle) - x * sin(angle))
    }

    private func joints(_ pose: Pose) -> Joints { Self.joints(pose, front: isFront) }

    private static func joints(_ pose: Pose, front: Bool) -> Joints {
        let hips = pose.point("h") ?? Point(x: 0, y: 0.93)
        let tilt = pose.number("t")
        let middle = rotate(-pose.number("c"), Body.back / 2, tilt)
        let top = rotate(0, Body.back, tilt)
        let shoulders = Point(x: hips.x + top.x, y: hips.y + top.y)
        let neck = rotate(0, Body.neck, tilt + pose.number("n"))

        func arm(_ side: Double, hand: Character, elbow: Character) -> Limb {
            limb(from: pose.shoulder(side, front: front), to: pose.point(hand), through: pose.point(elbow),
                 lengths: (Body.upperArm, Body.forearm), bends: -1, outward: front ? side : nil)
        }
        func leg(_ side: Double, ankle: Character, knee: Character) -> Limb {
            let turned = rotate(front ? side * Body.hip : 0, 0, tilt)
            return limb(from: Point(x: hips.x + turned.x, y: hips.y + turned.y), to: pose.point(ankle), through: pose.point(knee),
                        lengths: (Body.thigh, Body.shin), bends: 1, outward: front ? side : nil)
        }
        func toe(_ ankle: Point, _ side: Double, angle: Character) -> Point {
            if front { return Point(x: ankle.x + side * 0.07, y: ankle.y - 0.05) }
            let turn = pose.number(angle) * .pi / 180
            return Point(x: ankle.x + Body.foot * cos(turn), y: ankle.y - 0.03 * cos(turn) + Body.foot * sin(turn))
        }
        let nearLeg = leg(1, ankle: "l", knee: "K"), farLeg = leg(-1, ankle: "r", knee: "J")
        return Joints(nearArm: arm(1, hand: "a", elbow: "E"), farArm: arm(-1, hand: "b", elbow: "D"),
                      nearLeg: nearLeg, farLeg: farLeg,
                      nearToe: toe(nearLeg.end, 1, angle: "f"), farToe: toe(farLeg.end, -1, angle: "g"),
                      hips: hips, back: Point(x: hips.x + middle.x, y: hips.y + middle.y), shoulders: shoulders,
                      head: Point(x: shoulders.x + neck.x, y: shoulders.y + neck.y))
    }

    /// Finds the elbow or knee from both ends. From the front it points outward, from the side the way joints bend.
    private static func limb(from root: Point, to target: Point?, through given: Point?, lengths: (Double, Double),
                             bends: Double, outward side: Double?) -> Limb {
        let target = target ?? Point(x: root.x, y: root.y - lengths.0 - lengths.1)
        if let given { return Limb(root: root, joint: given, end: target) }
        let dx = target.x - root.x, dy = target.y - root.y
        let distance = max(1e-6, (dx * dx + dy * dy).squareRoot())
        let reach = min(max(distance, abs(lengths.0 - lengths.1) + 0.001), lengths.0 + lengths.1 - 0.001)
        let ux = dx / distance, uy = dy / distance
        let along = (lengths.0 * lengths.0 - lengths.1 * lengths.1 + reach * reach) / (2 * reach)
        let out = max(0, lengths.0 * lengths.0 - along * along).squareRoot()
        func joint(_ sign: Double) -> Point {
            Point(x: root.x + ux * along - uy * out * sign, y: root.y + uy * along + ux * out * sign)
        }
        var bent = joint(bends)
        if let side {
            let one = joint(1), other = joint(-1)
            bent = one.x * side >= other.x * side ? one : other
        }
        return Limb(root: root, joint: bent, end: Point(x: root.x + ux * reach, y: root.y + uy * reach))
    }

    // MARK: Reading the library

    init(isFront: Bool, isOnMat: Bool, loops: Bool, props: [Prop], poses: [Pose]) {
        self.isFront = isFront
        self.isOnMat = isOnMat
        self.loops = loops
        self.props = props
        self.poses = poses
        var xs: [Double] = [], ys: [Double] = [0]
        for pose in poses {
            let all = Self.joints(pose, front: isFront)
            for limb in [all.nearArm, all.farArm, all.nearLeg, all.farLeg] {
                xs += [limb.root.x, limb.joint.x, limb.end.x]
                ys += [limb.root.y, limb.joint.y, limb.end.y]
            }
            xs += [all.nearToe.x, all.farToe.x, all.head.x, all.back.x]
            ys += [all.nearToe.y, all.farToe.y, all.head.y, all.back.y]
        }
        let minX = (xs.min() ?? 0) - 0.14, maxX = (xs.max() ?? 0) + 0.14
        let minY = ys.min() ?? 0, maxY = (ys.max() ?? 1.8) + 0.14
        let height = maxY - minY
        size = max(maxX - minX, height + 0.1, 1.5)
        left = (minX + maxX) / 2 - size / 2
        top = maxY
        if isOnMat {
            bottom = (minY + maxY) / 2 - size / 2
        } else {
            // A low pose sits a little below the middle, not at the very bottom.
            bottom = minY - 0.05 - max(0, size - height - 0.1) * 0.35
        }
    }

    static func read(_ source: String) -> [String: Figure] {
        var figures: [String: Figure] = [:]
        for line in source.split(separator: "\n") {
            let words = line.split(separator: " ")
            if words.count == 3, words[1] == "=" {
                figures[String(words[0])] = figures[String(words[2])]
            } else if let (id, figure) = read(line: line) {
                figures[id] = figure
            }
        }
        return figures
    }

    /// Nil when anything in the line can't be read, so a test finds the mistake.
    static func read(line: Substring) -> (String, Figure)? {
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 3 else { return nil }
        let head = parts[0].split(separator: " ")
        guard head.count == 2 else { return nil }
        let view = head[1].split(separator: "+")
        let front = view.first == "front"

        var props: [Prop] = []
        for text in parts[1].components(separatedBy: ", ") where !text.isEmpty {
            guard let prop = readProp(text.split(separator: " ")) else { return nil }
            props.append(prop)
        }
        var poses: [Pose] = [], pose = Pose()
        for text in parts[2].split(separator: ">") {
            pose.seconds = 0.9
            for word in text.split(separator: " ") {
                guard set(word, on: &pose, front: front) else { return nil }
            }
            poses.append(pose)
        }
        guard !poses.isEmpty else { return nil }
        return (String(head[0]), Figure(isFront: front, isOnMat: view.contains("mat"), loops: view.contains("loop"), props: props, poses: poses))
    }

    private static func readNumbers(_ text: Substring) -> [Double]? {
        let numbers = text.split(separator: ",").map { Double($0) }
        return numbers.isEmpty || numbers.contains(nil) ? nil : numbers.compactMap { $0 }
    }

    private static func set(_ word: Substring, on pose: inout Pose, front: Bool) -> Bool {
        guard let key = word.first, let numbers = readNumbers(word.dropFirst()) else { return false }
        switch key {
        case "s":
            pose.seconds = numbers[0]
        case "t", "n", "c", "g":
            pose.values[key] = [numbers[0]]
        case "f":
            pose.values["f"] = [numbers[0]]
            pose.values["g"] = [numbers[0]]
        case "A", "B":
            guard numbers.count == 2 else { return false }
            let near = pose.shoulder(1, front: front), far = pose.shoulder(-1, front: front)
            if key == "A" { pose.values["a"] = [near.x + numbers[0], near.y + numbers[1]] }
            pose.values["b"] = [far.x + numbers[0], far.y + numbers[1]]
        case "h", "a", "b", "l", "r", "E", "D", "K", "J":
            guard numbers.count == 2 else { return false }
            pose.values[key] = numbers
            let far: [Character: Character] = ["a": "b", "l": "r", "E": "D", "K": "J"]
            if let other = far[key] { pose.values[other] = numbers }
        default:
            return false
        }
        return true
    }

    private static func readAnchor(_ text: Substring) -> Anchor? {
        switch text {
        case "a": return .nearHand
        case "b": return .farHand
        case "l": return .nearFoot
        case "k": return .nearKnee
        case "h": return .hips
        default:
            guard let pair = readNumbers(text), pair.count == 2 else { return nil }
            return .at(Point(x: pair[0], y: pair[1]))
        }
    }

    private static func readProp(_ words: [Substring]) -> Prop? {
        guard let kind = words.first else { return nil }
        let anchors = words.dropFirst().compactMap(readAnchor)
        let numbers = words.dropFirst().compactMap { Double($0) }
        switch (kind, numbers.count, anchors.count) {
        case ("bench", 3, _): return .bench(from: numbers[0], to: numbers[1], height: numbers[2])
        case ("box", 3, _): return .box(from: numbers[0], to: numbers[1], height: numbers[2])
        case ("rail", 3, _): return .rail(from: numbers[0], to: numbers[1], height: numbers[2])
        case ("bar", 2, _): return .bar(Point(x: numbers[0], y: numbers[1]))
        case ("wall", 1, _): return .wall(x: numbers[0])
        case ("post", 1, _): return .post(x: numbers[0])
        case ("band", _, 2): return .band(anchors[0], anchors[1])
        case ("pole", _, 2): return .pole(anchors[0], anchors[1])
        case ("db", _, 1), ("handle", _, 1): return .dumbbell(anchors[0])
        case ("kb", _, 1): return .kettlebell(anchors[0])
        case ("ball", _, 1): return .ball(anchors[0])
        case ("plate", _, 1): return .plate(anchors[0])
        case ("trap", _, 1): return .trapBar(anchors[0])
        default: return nil
        }
    }
}
