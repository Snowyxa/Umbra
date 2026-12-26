import Foundation

/// Up to a few things you want to reach every week, Monday to Sunday. Umbra counts them by itself.
public struct WeeklyGoals: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case workouts, strength, easyCardio, hardCardio, sleep, steps, stretching

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .workouts: return "Workouts"
            case .strength: return "Gym sessions"
            case .easyCardio: return "Easy cardio (zones 2–3)"
            case .hardCardio: return "Hard cardio (zones 4–5)"
            case .sleep: return "Nights of 85% sleep"
            case .steps: return "Days of 8000 steps"
            case .stretching: return "Days with stretching"
            }
        }

        public var options: [Int] {
            switch self {
            case .easyCardio: return [60, 90, 120, 150, 200, 250, 300]
            case .hardCardio: return [10, 20, 30, 45, 60, 75, 90]
            default: return Array(1...7)
            }
        }

        /// Where the wheel starts. Cardio follows the WHO: 150 easy or 75 hard minutes a week.
        public var start: Int {
            switch self {
            case .easyCardio: return 150
            case .hardCardio: return 75
            case .strength: return 2
            case .workouts, .stretching: return 3
            case .sleep, .steps: return 5
            }
        }

        public func text(_ amount: Int) -> String {
            self == .easyCardio || self == .hardCardio ? "\(amount) min" : "\(amount)"
        }
    }

    public struct Progress: Equatable, Identifiable, Sendable {
        public var kind: Kind
        public var done: Int
        public var target: Int
        public var id: Kind { kind }
        public var isReached: Bool { done >= target }
        public var fraction: Double { target > 0 ? min(1, Double(done) / Double(target)) : 0 }
        public var text: String { "\(done) of \(kind.text(target))" }
    }

    private var targets: [String: Int] = [:]

    public init() {}

    /// nil = not a goal.
    public subscript(kind: Kind) -> Int? {
        get { targets[kind.rawValue] }
        set { targets[kind.rawValue] = newValue }
    }

    public var isEmpty: Bool { targets.isEmpty }

    /// - Parameters:
    ///   - week: the days of this week so far. Demo days don't count.
    ///   - stretchDays: days of this week with a stretch routine.
    public func progress(week: [DaySummary], stretchDays: Int) -> [Progress] {
        let days = week.filter { !$0.isDemo }
        let workouts = days.flatMap(\.activities).filter(TrainedWeek.isWorkout)
        func zones(_ range: ClosedRange<Int>) -> Int {
            days.compactMap(\.zoneMinutes).filter { $0.count == 5 }.reduce(0) { $0 + $1[range].reduce(0, +) }
        }
        return Kind.allCases.compactMap { kind in
            guard let target = self[kind] else { return nil }
            let done: Int
            switch kind {
            case .workouts: done = workouts.count
            case .strength: done = workouts.filter(\.kind.isLifting).count
            case .easyCardio: done = zones(1...2)
            case .hardCardio: done = zones(3...4)
            case .sleep: done = days.filter { ($0.sleepPerformance ?? 0) >= 85 }.count
            case .steps: done = days.filter { ($0.steps ?? 0) >= 8000 }.count
            case .stretching: done = stretchDays
            }
            return Progress(kind: kind, done: done, target: target)
        }
    }
}
