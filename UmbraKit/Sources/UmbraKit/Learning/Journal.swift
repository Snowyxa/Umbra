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

/// Something from the evening before that may change how you wake up.
public enum Habit: String, Codable, CaseIterable, Sendable {
    case lateCoffee, alcohol, lateMeal, screens, stress, sick

    public var title: String {
        switch self {
        case .lateCoffee: return "Late coffee"
        case .alcohol: return "Alcohol"
        case .lateMeal: return "Late meal"
        case .screens: return "Screens in bed"
        case .stress: return "Stressed"
        case .sick: return "Sick"
        }
    }
}

/// The morning check-ins. Each is kept under the day you woke up, and its habits are those of the evening before.
public struct Journal: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var feeling: Feeling?
        /// nil = not answered. Empty = none of them, which is what a habit is compared with.
        public var habits: Set<Habit>?

        public init(feeling: Feeling? = nil, habits: Set<Habit>? = nil) {
            self.feeling = feeling
            self.habits = habits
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

    public mutating func toggle(_ habit: Habit, on day: DayKey) {
        var habits = self[day].habits ?? []
        habits.formSymmetricDifference([habit])
        self[day].habits = habits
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
        let mornings: [(habits: Set<Habit>, recovery: Double)] = history.compactMap { day in
            guard !day.isDemo, let habits = self[day.day].habits, let recovery = day.recovery else { return nil }
            return (habits, recovery)
        }
        return Habit.allCases.compactMap { habit -> Effect? in
            let with = mornings.filter { $0.habits.contains(habit) }.map(\.recovery)
            let without = mornings.filter { !$0.habits.contains(habit) }.map(\.recovery)
            guard with.count >= Self.minimumDays, without.count >= Self.minimumDays,
                  let a = Statistics.mean(with), let b = Statistics.mean(without),
                  abs(a - b) >= Self.smallestEffect else { return nil }
            return Effect(habit: habit, difference: (a - b).rounded())
        }
        .sorted { abs($0.difference) > abs($1.difference) }
    }
}
