import Foundation

/// What a move or sport asks from the body. An injury blocks some of these, never "everything".
public enum Stress: String, Codable, CaseIterable, Sendable {
    case jumping, sprinting, deepKnee, heavySpine, overhead, pressing, bentWrist, grip, hardCalf, groin, hardHamstring, neckLoad
}

/// The places an injury can sit.
public enum InjuryArea: String, Codable, CaseIterable, Identifiable, Sendable {
    case neck, shoulder, elbow, wrist, lowerBack, hip, groin, hamstring, knee, calf, ankle

    public var id: String { rawValue }

    public var title: String { self == .lowerBack ? "Lower back" : rawValue.capitalized }

    /// The body parts it touches, for stretches.
    public var bodyAreas: [BodyArea] {
        switch self {
        case .neck: return [.neck]
        case .shoulder: return [.shoulders]
        case .elbow, .wrist: return [.wrists]
        case .lowerBack: return [.lowerBack]
        case .hip, .groin: return [.hips]
        case .hamstring: return [.hamstrings]
        case .knee: return [.quads]
        case .calf: return [.calves]
        case .ankle: return [.ankles]
        }
    }

    /// Finds the area in plain words, English or Dutch.
    public static func find(in text: String) -> InjuryArea? {
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        func has(_ list: String...) -> Bool { list.contains { words.contains($0) } }
        if has("knee", "knees", "knie", "kneecap", "patella") { return .knee }
        if has("wrist", "wrists", "pols", "polsen", "hand") { return .wrist }
        if has("elbow", "elbows", "elleboog", "forearm") { return .elbow }
        if has("shoulder", "shoulders", "schouder", "rotator") { return .shoulder }
        if has("ankle", "ankles", "enkel", "foot") { return .ankle }
        if has("achilles", "calf", "calves", "kuit", "shin", "shins") { return .calf }
        if has("hamstring", "hamstrings") { return .hamstring }
        if has("groin", "lies", "adductor") { return .groin }
        if has("hip", "hips", "heup") { return .hip }
        if has("back", "rug", "spine") { return .lowerBack }
        if has("neck", "nek") { return .neck }
        return nil
    }

    /// Off as soon as it clearly hurts (4 or more).
    var highStress: Set<Stress> {
        switch self {
        case .neck: return [.neckLoad, .overhead]
        case .shoulder: return [.overhead]
        case .elbow: return [.grip]
        case .wrist: return [.bentWrist]
        case .lowerBack: return [.heavySpine]
        case .hip: return [.jumping, .sprinting]
        case .groin: return [.groin, .sprinting]
        case .hamstring: return [.sprinting, .hardHamstring]
        case .knee: return [.jumping, .deepKnee]
        case .calf: return [.jumping, .sprinting, .hardCalf]
        case .ankle: return [.jumping, .sprinting]
        }
    }

    /// Off too when it hurts a lot (6 or more).
    var allStress: Set<Stress> {
        switch self {
        case .neck: return highStress.union([.heavySpine, .pressing])
        case .shoulder: return highStress.union([.pressing])
        case .elbow: return highStress.union([.bentWrist])
        case .wrist: return highStress.union([.grip])
        case .lowerBack: return highStress.union([.jumping, .sprinting, .deepKnee])
        case .hip: return highStress.union([.deepKnee, .groin])
        case .groin: return highStress.union([.jumping, .deepKnee])
        case .hamstring: return highStress.union([.jumping, .heavySpine])
        case .knee: return highStress.union([.sprinting])
        case .calf: return highStress
        case .ankle: return highStress.union([.hardCalf])
        }
    }

    /// Rebuilding, in three steps: hold still → slow and strong → springy again.
    /// This order (with pain up to 3 out of 10 allowed) beat eccentric-only training in a trial on
    /// jumper's knee (Breda 2021); for the other areas it's the same idea, with less proof.
    public var rebuild: [[String]] {
        switch self {
        case .neck: return [["scap-push-up"], ["db-row", "scap-push-up"], ["farmer-carry", "db-row"]]
        case .shoulder: return [["shoulder-hold", "scap-push-up"], ["external-rotation", "ytw"], ["landmine-press", "external-rotation"]]
        case .elbow: return [["wrist-hold"], ["wrist-eccentric", "forearm-rotation"], ["farmer-carry", "wrist-eccentric"]]
        case .wrist: return [["wrist-hold"], ["forearm-rotation", "wrist-eccentric"], ["farmer-carry", "forearm-rotation"]]
        case .lowerBack: return [["dead-bug"], ["hip-thrust", "side-plank"], ["single-leg-rdl", "farmer-carry"]]
        case .hip: return [["adductor-squeeze", "side-plank"], ["hip-thrust", "step-down"], ["lateral-bound", "split-squat"]]
        case .groin: return [["adductor-squeeze"], ["copenhagen", "hip-thrust"], ["lateral-bound", "copenhagen"]]
        case .hamstring: return [["hip-thrust"], ["hamstring-walkout", "single-leg-rdl"], ["nordic-curl", "kb-swing"]]
        case .knee: return [["wall-sit"], ["spanish-squat", "step-down"], ["split-squat", "pogo-jumps"]]
        case .calf: return [["calf-hold"], ["calf-raise", "tib-raise"], ["pogo-jumps", "calf-raise"]]
        case .ankle: return [["calf-hold", "single-leg-balance"], ["calf-raise", "single-leg-balance"], ["pogo-jumps", "lateral-bound"]]
        }
    }
}

/// One injury, with how much it hurt over time.
public struct Injury: Codable, Equatable, Identifiable, Sendable {
    public enum Side: String, Codable, CaseIterable, Sendable {
        case left, right, both
        public var title: String { rawValue.capitalized }
    }

    public struct Check: Codable, Equatable, Sendable {
        public var date: Date
        /// 0 (nothing) to 10 (worst).
        public var pain: Int

        public init(date: Date, pain: Int) {
            self.date = date
            self.pain = min(max(pain, 0), 10)
        }
    }

    public var id: String
    public var area: InjuryArea
    public var side: Side
    public var checks: [Check]
    /// Set when it's over. Kept in the log, so you see what comes back.
    public var healedAt: Date?
    /// What the body check pointed at, if you did one.
    public var finding: String?

    public init(id: String = UUID().uuidString, area: InjuryArea, side: Side = .both, pain: Int, at date: Date = Date(), finding: String? = nil) {
        self.id = id
        self.area = area
        self.side = side
        checks = [Check(date: date, pain: pain)]
        self.finding = finding
    }

    public var isActive: Bool { healedAt == nil }
    public var pain: Int { checks.last?.pain ?? 0 }
    public var startedAt: Date { checks.first?.date ?? .distantPast }

    public var title: String { side == .both ? area.title : "\(side.title) \(area.title.lowercased())" }

    /// One number a day: a second check on the same day replaces the first.
    public mutating func check(pain: Int, at date: Date, calendar: Calendar) {
        checks.removeAll { calendar.isDate($0.date, inSameDayAs: date) }
        checks.append(Check(date: date, pain: pain))
        checks.sort { $0.date < $1.date }
        if checks.count > 120 { checks.removeFirst(checks.count - 120) }
    }

    public func days(until now: Date) -> Int { max(0, Int(now.timeIntervalSince(startedAt) / 86400)) }

    /// Which part of rebuilding fits: it only moves up when the last checks were calm, never by date alone.
    public var stage: Int {
        if pain >= 4 { return 0 }
        let calm = checks.reversed().prefix { $0.pain <= 3 }.count
        let quiet = checks.reversed().prefix { $0.pain <= 1 }.count
        return quiet >= 4 ? 2 : calm >= 3 ? 1 : 0
    }

    /// Not better after two weeks: at least 2 points less pain than on the first day counts as better.
    public func isStuck(now: Date) -> Bool {
        guard isActive, days(until: now) >= 14, checks.count >= 2, pain >= 2, let first = checks.first else { return false }
        return pain > first.pain - 2
    }
}

/// What an injury means for training: what to skip and for how long, and what you can still do.
public struct InjuryAdvice: Equatable, Sendable {
    public enum Level: Int, Sendable, Comparable {
        case trainOn, adapt, rest, professional
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    public var level: Level
    public var headline: String
    public var skip: String
    public var still: String
    /// Days until Umbra asks again.
    public var checkAgainInDays: Int
    public var seeSomeone: String?

    public static let stageNames = ["Hold still", "Slow and strong", "Springy again"]

    public static func make(for injury: Injury, now: Date) -> InjuryAdvice {
        let pain = injury.pain
        let area = injury.area
        let level: Level = pain >= 8 ? .professional : pain >= 6 ? .rest : pain >= 4 ? .adapt : .trainOn
        let headline: String, checkAgain: Int
        switch level {
        case .trainOn: headline = "Keep training"; checkAgain = 3
        case .adapt: headline = "Train around it"; checkAgain = 2
        case .rest: headline = "Rest this part"; checkAgain = 3
        case .professional: headline = "Get it looked at"; checkAgain = 1
        }
        let skip: String
        switch level {
        case .trainOn:
            skip = "Nothing for now. Up to 3 out of 10 while training is fine if it's back to normal the next morning."
        case .adapt:
            skip = "Skip \(Self.words(area.highStress)) for 2 days, then check again. Umbra already swapped those moves."
        case .rest:
            skip = "Skip \(Self.words(area.allStress)) for at least 3 days, and until two checks in a row are 3 or lower."
        case .professional:
            skip = "No sport or lifting with this part until someone has examined it."
        }
        var someone: String?
        if level == .professional {
            someone = "Pain this strong needs a doctor or physio now, not an app."
        } else if injury.isStuck(now: now) {
            someone = "It's \(injury.days(until: now)) days and not clearly better. Time for a physio."
        }
        return InjuryAdvice(level: level, headline: headline, skip: skip, still: stillFine(area, level), checkAgainInDays: checkAgain, seeSomeone: someone)
    }

    /// Tennis and volleyball: play, play less, or sit out.
    public static func sport(_ kind: SessionKind, injuries: [Injury]) -> String? {
        guard kind == .tennis || kind == .volleyball,
              let worst = injuries.filter(\.isActive).max(by: { $0.pain < $1.pain }), worst.pain >= 4 else { return nil }
        let name = worst.title.lowercased()
        if worst.pain >= 6 { return "Sit \(kind.title.lowercased()) out today. Your \(name) is at \(worst.pain) out of 10. Come back after two checks of 3 or lower." }
        let tip: String
        switch worst.area {
        case .knee, .ankle, .calf: tip = "no sprints for lost balls, no full jumps"
        case .wrist, .elbow: tip = "no hard serves, softer strings and a slightly thicker grip help"
        case .shoulder, .neck: tip = "no serves or smashes, groundstrokes only"
        default: tip = "easy rallies, no wide lunges"
        }
        return "Play half as long, and no match: \(tip). Stop when your \(name) goes above 5 out of 10."
    }

    static func words(_ stresses: Set<Stress>) -> String {
        let names: [(Stress, String)] = [
            (.jumping, "jumps"), (.sprinting, "sprints"), (.deepKnee, "deep knee bends"), (.heavySpine, "heavy lifts from the floor"),
            (.overhead, "overhead work"), (.pressing, "pressing"), (.bentWrist, "weight on a bent wrist"), (.grip, "heavy gripping"),
            (.hardCalf, "hard calf work"), (.groin, "wide side steps"), (.hardHamstring, "hard hamstring work"), (.neckLoad, "load on the neck")
        ]
        let list = names.filter { stresses.contains($0.0) }.map(\.1)
        guard let last = list.last else { return "nothing" }
        return list.count == 1 ? last : list.dropLast().joined(separator: ", ") + " and " + last
    }

    private static func stillFine(_ area: InjuryArea, _ level: Level) -> String {
        if level == .trainOn { return "Everything, plus the two rebuild moves in your gym session." }
        let base: String
        switch area {
        case .knee, .calf, .ankle, .hamstring, .groin, .hip: base = "Upper body, core and easy cycling if that's pain-free"
        case .wrist, .elbow: base = "Legs, core, and pressing on handles with a straight wrist"
        case .shoulder, .neck: base = "Legs, core, easy running or cycling"
        case .lowerBack: base = "Walking, hip thrusts, dead bugs and most upper-body work"
        }
        return level == .professional ? "Gentle walking, if it doesn't hurt." : base + "."
    }
}

/// Which stresses each move has, and what to do instead.
public enum MoveSafety {
    static let stresses: [String: Set<Stress>] = [
        "box-jump": [.jumping, .deepKnee], "lateral-bound": [.jumping, .groin], "pogo-jumps": [.jumping, .hardCalf],
        "med-ball-rotation": [.heavySpine], "med-ball-slam": [.overhead], "kb-swing": [.heavySpine, .grip],
        "trap-bar-deadlift": [.heavySpine, .grip, .neckLoad], "split-squat": [.deepKnee], "goblet-squat": [.deepKnee],
        "single-leg-rdl": [.hardHamstring], "pull-up": [.overhead, .grip], "weighted-pull-up": [.overhead, .grip], "band-pull-up": [.overhead, .grip],
        "db-row": [.grip], "landmine-press": [.pressing], "push-up": [.bentWrist, .pressing], "incline-push-up": [.bentWrist, .pressing],
        "decline-push-up": [.bentWrist, .pressing, .overhead], "push-up-handles": [.pressing], "pike-push-up": [.bentWrist, .pressing, .overhead],
        "support-hold": [.pressing, .grip], "dip": [.pressing, .grip],
        "inverted-row": [.grip], "nordic-curl": [.hardHamstring], "copenhagen": [.groin], "calf-raise": [.hardCalf],
        "box-pistol": [.deepKnee], "reverse-lunge": [.deepKnee], "step-down": [.deepKnee], "farmer-carry": [.grip, .neckLoad], "knee-raise": [.grip], "leg-raise": [.grip], "tuck-l-sit": [.pressing],
        "external-rotation": [.overhead], "ytw": [.overhead], "wrist-eccentric": [.grip], "pallof-press": []
    ]

    /// The first of these that's safe takes the move's place.
    static let swaps: [String: [String]] = [
        "box-jump": ["hip-thrust"], "lateral-bound": ["step-down", "side-plank"], "pogo-jumps": ["calf-hold"],
        "med-ball-rotation": ["pallof-press"], "med-ball-slam": ["pallof-press"], "kb-swing": ["hip-thrust"],
        "trap-bar-deadlift": ["hip-thrust"], "split-squat": ["wall-sit", "hip-thrust"], "goblet-squat": ["wall-sit", "hip-thrust"],
        "reverse-lunge": ["wall-sit", "hip-thrust"], "step-down": ["wall-sit", "hip-thrust"], "box-pistol": ["wall-sit"], "single-leg-rdl": ["hip-thrust"],
        "pull-up": ["inverted-row", "scap-push-up"], "weighted-pull-up": ["inverted-row", "scap-push-up"], "band-pull-up": ["inverted-row", "scap-push-up"],
        "db-row": ["scap-push-up"], "inverted-row": ["scap-push-up"], "landmine-press": ["shoulder-hold"],
        "push-up": ["push-up-handles", "scap-push-up"], "incline-push-up": ["push-up-handles", "scap-push-up"],
        "decline-push-up": ["push-up-handles", "scap-push-up"], "push-up-handles": ["scap-push-up"],
        "pike-push-up": ["push-up-handles", "scap-push-up"], "support-hold": ["push-up-handles", "scap-push-up"], "dip": ["push-up-handles", "scap-push-up"],
        "nordic-curl": ["hip-thrust"], "copenhagen": ["adductor-squeeze"], "calf-raise": ["calf-hold"], "farmer-carry": ["side-plank"],
        "knee-raise": ["reverse-crunch"], "leg-raise": ["reverse-crunch"], "tuck-l-sit": ["hollow-hold"],
        "external-rotation": ["shoulder-hold"], "ytw": ["scap-push-up"], "wrist-eccentric": ["wrist-hold"]
    ]

    /// What today's injuries take off the table.
    public static func blocked(by injuries: [Injury]) -> Set<Stress> {
        injuries.filter(\.isActive).reduce(into: []) { result, injury in
            if injury.pain >= 6 { result.formUnion(injury.area.allStress) } else if injury.pain >= 4 { result.formUnion(injury.area.highStress) }
        }
    }

    public static func isSafe(_ movementID: String, blocked: Set<Stress>) -> Bool {
        (stresses[movementID] ?? []).isDisjoint(with: blocked)
    }

    static func replacement(for movementID: String, blocked: Set<Stress>) -> String? {
        (swaps[movementID] ?? []).first { isSafe($0, blocked: blocked) }
    }
}
