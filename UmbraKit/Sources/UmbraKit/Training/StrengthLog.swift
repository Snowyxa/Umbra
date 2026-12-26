import Foundation

/// A gym exercise you can log weights for.
public struct Lift: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// The part it trains most: chest, back, shoulders, arms, lower or core.
    public let main: GymFocus
    /// Parts that work along. They count for half a set.
    public let helps: [GymFocus]

    /// `main`, but by the small muscle where there is one: triceps, rear delts.
    public var muscle: GymFocus {
        switch id {
        case "rear-delt-fly", "face-pull": return .rearDelts
        case "triceps-pushdown", "skull-crusher", "overhead-triceps", "close-grip-bench": return .triceps
        case "wrist-curl", "reverse-wrist-curl", "reverse-curl": return .forearms
        default: return main == .arms ? .biceps : main
        }
    }

    /// What lights up in its figure. The figure has no biceps or triceps of its own: the upper arm belongs to the shoulders.
    public var areas: [BodyArea] {
        if let movement = TrainingLibrary.movement(id) { return movement.areas }
        switch id {
        case "deadlift", "back-extension": return [.lowerBack, .hamstrings]
        case "romanian-deadlift", "leg-curl": return [.hamstrings, .glutes]
        case "standing-calf-raise", "seated-calf-raise": return [.calves]
        case "hip-abduction", "hip-adduction": return [.hips, .glutes]
        default: break
        }
        switch muscle {
        case .chest: return [.chest]
        case .back: return [.upperBack]
        case .rearDelts: return [.shoulders, .upperBack]
        case .shoulders, .biceps, .triceps: return [.shoulders]
        case .forearms: return [.wrists]
        case .core: return [.core]
        default: return [.quads, .glutes]
        }
    }
}

public enum LiftLibrary {
    /// The parts of the body that sets are counted for.
    public static let parts: [GymFocus] = [.chest, .back, .shoulders, .arms, .lower, .core]

    public static func lift(_ id: String) -> Lift? { byID[id] }

    /// Every word has to be in the name: "db bench" finds the dumbbell one too.
    public static func search(_ text: String) -> [Lift] {
        let words = text.lowercased().replacingOccurrences(of: "db", with: "dumbbell").split(separator: " ")
        return all.filter { lift in words.allSatisfy { lift.name.lowercased().contains($0) } }
    }

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// The usual gym exercises, and the strength moves of Umbra's own workouts.
    public static let all: [Lift] = [
        l("bench-press", "Bench press", .chest, .arms, .shoulders), l("incline-bench", "Incline bench press", .chest, .shoulders, .arms),
        l("db-bench", "Dumbbell bench press", .chest, .arms, .shoulders), l("incline-db-bench", "Incline dumbbell press", .chest, .shoulders, .arms),
        l("chest-press", "Chest press machine", .chest, .arms), l("cable-fly", "Cable fly", .chest), l("pec-deck", "Pec deck", .chest),
        l("dip", "Dip", .chest, .arms, .shoulders), l("push-up", "Push-up", .chest, .arms, .core),
        l("deadlift", "Deadlift", .back, .lower, .core), l("barbell-row", "Barbell row", .back, .arms),
        l("db-row", "One-arm dumbbell row", .back, .arms), l("cable-row", "Seated cable row", .back, .arms),
        l("t-bar-row", "T-bar row", .back, .arms), l("lat-pulldown", "Lat pulldown", .back, .arms), l("pull-up", "Pull-up", .back, .arms),
        l("muscle-up", "Muscle-up", .back, .arms, .chest), l("front-lever-row", "Front lever row", .back, .arms, .core),
        l("chin-up", "Chin-up", .back, .arms), l("inverted-row", "Inverted row", .back, .arms), l("pullover", "Pullover", .back, .chest),
        l("back-extension", "Back extension", .back, .lower), l("shrug", "Shrug", .back),
        l("pike-push-up", "Pike push-up", .shoulders, .arms), l("handstand-push-up", "Handstand push-up", .shoulders, .arms),
        l("overhead-press", "Overhead press", .shoulders, .arms), l("db-shoulder-press", "Dumbbell shoulder press", .shoulders, .arms),
        l("shoulder-press-machine", "Shoulder press machine", .shoulders, .arms), l("arnold-press", "Arnold press", .shoulders, .arms),
        l("landmine-press", "Half-kneeling landmine press", .shoulders, .chest, .core), l("lateral-raise", "Lateral raise", .shoulders),
        l("front-raise", "Front raise", .shoulders), l("rear-delt-fly", "Rear delt fly", .shoulders, .back), l("face-pull", "Face pull", .shoulders, .back),
        l("upright-row", "Upright row", .shoulders, .back),
        l("biceps-curl", "Dumbbell curl", .arms), l("barbell-curl", "Barbell curl", .arms), l("hammer-curl", "Hammer curl", .arms),
        l("preacher-curl", "Preacher curl", .arms), l("cable-curl", "Cable curl", .arms), l("triceps-pushdown", "Triceps pushdown", .arms),
        l("skull-crusher", "Skull crusher", .arms), l("overhead-triceps", "Overhead triceps extension", .arms),
        l("close-grip-bench", "Close-grip bench press", .arms, .chest), l("wrist-curl", "Wrist curl", .arms),
        l("reverse-wrist-curl", "Reverse wrist curl", .arms), l("reverse-curl", "Reverse curl", .arms),
        l("squat", "Back squat", .lower, .core), l("front-squat", "Front squat", .lower, .core), l("goblet-squat", "Goblet squat", .lower, .core),
        l("pistol-squat", "Pistol squat", .lower, .core),
        l("hack-squat", "Hack squat", .lower), l("smith-squat", "Smith machine squat", .lower), l("leg-press", "Leg press", .lower),
        l("split-squat", "Rear-foot elevated split squat", .lower), l("lunge", "Lunge", .lower), l("step-up", "Weighted step-up", .lower),
        l("leg-extension", "Leg extension", .lower), l("leg-curl", "Leg curl", .lower), l("romanian-deadlift", "Romanian deadlift", .lower, .back),
        l("single-leg-rdl", "Single-leg Romanian deadlift", .lower), l("trap-bar-deadlift", "Trap-bar deadlift", .lower, .back),
        l("sumo-deadlift", "Sumo deadlift", .lower, .back), l("hip-thrust", "Hip thrust", .lower), l("hip-abduction", "Hip abduction machine", .lower),
        l("hip-adduction", "Hip adduction machine", .lower), l("calf-raise", "Slow single-leg calf raise", .lower),
        l("standing-calf-raise", "Standing calf raise", .lower), l("seated-calf-raise", "Seated calf raise", .lower),
        l("kb-swing", "Kettlebell swing", .lower, .back),
        l("cable-crunch", "Cable crunch", .core), l("hanging-leg-raise", "Hanging leg raise", .core), l("ab-wheel", "Ab wheel", .core),
        l("weighted-sit-up", "Weighted sit-up", .core), l("wood-chop", "Cable wood chop", .core), l("russian-twist", "Russian twist", .core)
    ]

    private static func l(_ id: String, _ name: String, _ main: GymFocus, _ helps: GymFocus...) -> Lift {
        Lift(id: id, name: name, main: main, helps: helps)
    }
}

/// The weights you lifted: every set, your records, and how much each part of your body got this week.
public struct StrengthLog: Codable, Equatable, Sendable {
    public struct LiftSet: Codable, Equatable, Hashable, Sendable {
        /// What you added. 0 = only your body.
        public var kg: Double
        public var reps: Int

        public init(kg: Double, reps: Int) {
            self.kg = kg
            self.reps = reps
        }

        /// "60 kg × 8", "12 reps"
        public var text: String { kg > 0 ? "\(StrengthLog.weight(kg)) × \(reps)" : "\(reps) reps" }

        /// The most you could probably lift once (Epley: kg × (1 + reps ÷ 30)). Past 12 reps it's a wild guess, so nil.
        public var oneRepMax: Double? {
            guard kg > 0, (1...12).contains(reps) else { return nil }
            return reps == 1 ? kg : kg * (1 + Double(reps) / 30)
        }
    }

    /// One exercise on one day.
    public struct Entry: Codable, Equatable, Sendable {
        public var day: DayKey
        public var liftID: String
        public var sets: [LiftSet]
    }

    public struct Load: Equatable, Sendable, Identifiable {
        public var part: GymFocus
        /// Main exercises count 1, helping ones a half.
        public var sets: Double
        public var id: GymFocus { part }
    }

    public private(set) var entries: [Entry] = []

    public init() {}

    public static func weight(_ kg: Double) -> String {
        kg == kg.rounded() ? "\(Int(kg)) kg" : String(format: "%.1f kg", kg)
    }

    /// True when it's your best ever, once there's something to beat.
    @discardableResult
    public mutating func add(_ set: LiftSet, of liftID: String, on day: DayKey) -> Bool {
        let before = best(liftID)
        if let index = entries.firstIndex(where: { $0.day == day && $0.liftID == liftID }) {
            entries[index].sets.append(set)
        } else {
            entries.append(Entry(day: day, liftID: liftID, sets: [set]))
        }
        guard let before, let now = set.oneRepMax else { return false }
        return now > before.oneRepMax + 0.01
    }

    public mutating func removeLastSet(of liftID: String, on day: DayKey) {
        guard let index = entries.firstIndex(where: { $0.day == day && $0.liftID == liftID }) else { return }
        entries[index].sets.removeLast()
        if entries[index].sets.isEmpty { entries.remove(at: index) }
    }

    public func sets(of liftID: String, on day: DayKey) -> [LiftSet] {
        entries.first { $0.day == day && $0.liftID == liftID }?.sets ?? []
    }

    /// The last day before this one that you did it.
    public func previous(_ liftID: String, before day: DayKey) -> Entry? {
        entries.filter { $0.liftID == liftID && $0.day < day }.max { $0.day < $1.day }
    }

    /// Your next set starts where you were: this day's last set, or the first one of last time.
    public func suggestion(for liftID: String, on day: DayKey) -> LiftSet {
        sets(of: liftID, on: day).last ?? previous(liftID, before: day)?.sets.first ?? LiftSet(kg: 0, reps: 8)
    }

    public func best(_ liftID: String) -> (set: LiftSet, day: DayKey, oneRepMax: Double)? {
        entries.filter { $0.liftID == liftID }
            .flatMap { entry in entry.sets.compactMap { set in set.oneRepMax.map { (set: set, day: entry.day, oneRepMax: $0) } } }
            .max { $0.oneRepMax < $1.oneRepMax }
    }

    /// The best estimated maximum of every day you did it, oldest first.
    public func progress(_ liftID: String) -> [(day: DayKey, oneRepMax: Double)] {
        entries.filter { $0.liftID == liftID }
            .compactMap { entry in entry.sets.compactMap(\.oneRepMax).max().map { (day: entry.day, oneRepMax: $0) } }
            .sorted { $0.day < $1.day }
    }

    /// Everything you ever logged, the last one first.
    public var recentLifts: [String] {
        var seen: Set<String> = []
        return entries.sorted { $0.day > $1.day }.map(\.liftID).filter { seen.insert($0).inserted }
    }

    public func lifts(on day: DayKey) -> [Entry] { entries.filter { $0.day == day } }

    /// Kilos moved on a day: weight × reps, all sets together.
    public func volume(on day: DayKey) -> Double {
        lifts(on: day).flatMap(\.sets).reduce(0) { $0 + $1.kg * Double($1.reps) }
    }

    /// Sets a week that make a muscle grow well (Schoenfeld et al. 2017: 10 or more).
    public static let goodSets = 10.0

    /// How much every part got from one day to another, both included.
    public func load(from first: DayKey, to last: DayKey) -> [Load] {
        var totals: [GymFocus: Double] = [:]
        for entry in entries where entry.day >= first && entry.day <= last {
            guard let lift = LiftLibrary.lift(entry.liftID) else { continue }
            totals[lift.main, default: 0] += Double(entry.sets.count)
            for part in lift.helps { totals[part, default: 0] += Double(entry.sets.count) / 2 }
        }
        return LiftLibrary.parts.map { Load(part: $0, sets: totals[$0] ?? 0) }
    }

    /// The muscles you logged a main exercise for: the answer to "what did you train?".
    public func trained(on day: DayKey) -> [GymFocus] {
        let muscles = Set(lifts(on: day).compactMap { LiftLibrary.lift($0.liftID)?.muscle })
        return GymFocus.allCases.filter(muscles.contains)
    }
}
