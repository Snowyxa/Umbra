import Foundation

/// How you feel in the morning. The only thing the band can't measure, and what Recovery learns from.
public enum Feeling: Int, Codable, CaseIterable, Sendable {
    case tired = 1
    case ok = 2
    case great = 3

    public var title: String {
        switch self {
        case .tired: return "Tired"
        case .ok: return "OK"
        case .great: return "Great"
        }
    }
}

/// Something from the day or evening before that may change how you wake up.
public enum Habit: String, Codable, CaseIterable, Sendable {
    case lateCoffee, alcohol, lateMeal, screens, stress, sick
    // Extras: you choose which ones the check-in asks.
    case noCaffeine, enoughWater, enoughProtein, vegetables, fasting, sugar, nicotine
    case creatine, magnesium, melatonin, omega3, medicine
    case lateWorkout, stretched, sauna, coldShower, hotShower, massage, daylight
    case meditated, readBook, friends, studiedLate, gaming, earplugs, sleepMask
    case sharedBed, otherBed, travelled, warmRoom, noise, pain, allergies, headache

    /// What a new check-in asks, and all it could ask before you could choose.
    public static let defaults: [Habit] = [.lateCoffee, .alcohol, .lateMeal, .screens, .stress, .sick]

    public var title: String {
        switch self {
        case .lateCoffee: return "Late coffee"
        case .alcohol: return "Alcohol"
        case .lateMeal: return "Late meal"
        case .screens: return "Screens in bed"
        case .stress: return "Stressed"
        case .sick: return "Sick"
        case .noCaffeine: return "No caffeine"
        case .enoughWater: return "Enough water"
        case .enoughProtein: return "Enough protein"
        case .vegetables: return "Vegetables"
        case .fasting: return "Fasting"
        case .sugar: return "A lot of sugar"
        case .nicotine: return "Nicotine"
        case .creatine: return "Creatine"
        case .magnesium: return "Magnesium"
        case .melatonin: return "Melatonin"
        case .omega3: return "Omega-3"
        case .medicine: return "Medicine"
        case .lateWorkout: return "Late workout"
        case .stretched: return "Stretched"
        case .sauna: return "Sauna"
        case .coldShower: return "Cold shower"
        case .hotShower: return "Hot shower"
        case .massage: return "Massage"
        case .daylight: return "Morning daylight"
        case .meditated: return "Meditated"
        case .readBook: return "Read a book"
        case .friends: return "Saw friends"
        case .studiedLate: return "Studied late"
        case .gaming: return "Gamed late"
        case .earplugs: return "Earplugs"
        case .sleepMask: return "Sleep mask"
        case .sharedBed: return "Shared bed"
        case .otherBed: return "Other bed"
        case .travelled: return "Travelled"
        case .warmRoom: return "Warm bedroom"
        case .noise: return "Noise"
        case .pain: return "Pain"
        case .allergies: return "Allergies"
        case .headache: return "Headache"
        }
    }
}

/// The morning check-ins. Each is kept under the day you woke up, and its habits are those of the evening before.
public struct Journal: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var feeling: Feeling?
        /// nil = not answered. Empty = none of them, which is what a habit is compared with.
        public var habits: Set<Habit>?
        /// What the check-in could ask that day. A habit you follow since last week wasn't a "no" before that.
        /// nil = the first six, from before you could choose.
        public var asked: Set<Habit>?

        public init(feeling: Feeling? = nil, habits: Set<Habit>? = nil, asked: Set<Habit>? = nil) {
            self.feeling = feeling
            self.habits = habits
            self.asked = asked
        }

        /// True or false when you answered, nil when it wasn't asked.
        func had(_ habit: Habit) -> Bool? {
            guard let habits else { return nil }
            if habits.contains(habit) { return true }
            return (asked ?? Set(Habit.defaults)).contains(habit) ? false : nil
        }

        public var isDone: Bool { feeling != nil && habits != nil }

        /// "Great · Alcohol", for the closed card.
        public var summary: String {
            var parts = [feeling?.title].compactMap { $0 }
            if let habits {
                parts += habits.isEmpty ? ["Nothing special"] : Habit.allCases.filter(habits.contains).map(\.title)
            }
            return parts.joined(separator: " · ")
        }
    }

    private var days: [String: Entry] = [:]

    public init() {}

    public subscript(day: DayKey) -> Entry {
        get { days[day.description] ?? Entry() }
        set { days[day.description] = newValue == Entry() ? nil : newValue }
    }

    /// - Parameter asked: the habits the check-in shows.
    public mutating func toggle(_ habit: Habit, on day: DayKey, asked: [Habit] = Habit.defaults) {
        var habits = self[day].habits ?? []
        habits.formSymmetricDifference([habit])
        answer(habits, on: day, asked: asked)
    }

    public mutating func answer(_ habits: Set<Habit>, on day: DayKey, asked: [Habit] = Habit.defaults) {
        self[day].habits = habits
        self[day].asked = Set(asked) == Set(Habit.defaults) ? nil : Set(asked)
    }

    // MARK: - What your habits do

    public struct Effect: Equatable, Sendable {
        public var habit: Habit
        /// Recovery points with it, minus without it.
        public var difference: Double
    }

    /// Mornings with and without a habit needed before it says anything, like WHOOP's five and five.
    public static let minimumDays = 5
    /// Smaller differences in recovery are noise.
    public static let smallestEffect = 3.0

    /// The habits that go with a clearly different recovery, biggest first. It's what happened together, not proof.
    public func effects(_ history: [DaySummary]) -> [Effect] {
        let mornings: [(entry: Entry, recovery: Double)] = history.compactMap { day in
            guard !day.isDemo, self[day.day].habits != nil, let recovery = day.recovery else { return nil }
            return (self[day.day], recovery)
        }
        return Habit.allCases.compactMap { habit -> Effect? in
            let with = mornings.filter { $0.entry.had(habit) == true }.map(\.recovery)
            let without = mornings.filter { $0.entry.had(habit) == false }.map(\.recovery)
            guard with.count >= Self.minimumDays, without.count >= Self.minimumDays,
                  let a = Statistics.mean(with), let b = Statistics.mean(without),
                  abs(a - b) >= Self.smallestEffect else { return nil }
            return Effect(habit: habit, difference: (a - b).rounded())
        }
        .sorted { abs($0.difference) > abs($1.difference) }
    }
}
