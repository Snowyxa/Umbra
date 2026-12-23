import Foundation

/// What you really did this week, for the Workouts page. Weekday 1 = Monday … 7 = Sunday.
public struct TrainedWeek: Equatable, Sendable {
    /// Workouts per weekday, oldest first.
    public let days: [Int: [ActivitySummary]]

    public init(_ activities: [Int: [ActivitySummary]]) {
        days = activities.mapValues { list in list.filter(Self.isWorkout).sorted { $0.start < $1.start } }
    }

    /// Sleep isn't training and stretching has its own page. A walk or bike ride Umbra found by itself is just
    /// getting around; one you logged yourself does count.
    public static func isWorkout(_ activity: ActivitySummary) -> Bool {
        switch activity.kind {
        case .sleep, .nap, .stretching: return false
        case .walking, .biking: return !activity.wasAutoDetected
        default: return true
        }
    }

    public func minutes(on weekday: Int) -> Int { (days[weekday] ?? []).reduce(0) { $0 + $1.durationMinutes } }

    public var totalMinutes: Int { (1...7).reduce(0) { $0 + minutes(on: $1) } }

    /// Newest first.
    public var workouts: [ActivitySummary] { days.values.flatMap { $0 }.sorted { $0.start > $1.start } }

    /// "3 workouts · 4 h 10 min"
    public var text: String {
        let count = workouts.count
        guard count > 0 else { return "Nothing logged yet" }
        return "\(count) \(count == 1 ? "workout" : "workouts") · \(Self.length(totalMinutes))"
    }

    public static func length(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

/// The one-tap choices under "Log a workout": what you do most comes first.
public enum WorkoutShortcuts {
    static let usual: [ActivitySummary.Kind] = [.weightlifting, .running, .cycling]

    public static func kinds(logged: [ActivitySummary], plan: WeekPlan, count: Int = 3) -> [ActivitySummary.Kind] {
        var times: [ActivitySummary.Kind: Int] = [:]
        for activity in logged where TrainedWeek.isWorkout(activity) && activity.kind != .activity {
            times[activity.kind, default: 0] += 1
        }
        for session in (1...7).flatMap(plan.sessions(on:)) where session.kind != .mobility {
            if let kind = session.kind.activityKind { times[kind, default: 0] += 1 }
        }
        let order = ActivitySummary.Kind.allCases
        let own = order.enumerated()
            .filter { times[$0.element] != nil }
            .sorted { first, second in
                let a = times[first.element] ?? 0, b = times[second.element] ?? 0
                return a == b ? first.offset < second.offset : a > b
            }
            .map(\.element)
        return Array((own + usual.filter { times[$0] == nil }).prefix(count))
    }

    /// The length to suggest: planned for today, else as long as last time, else an hour.
    public static func minutes(for kind: ActivitySummary.Kind, logged: [ActivitySummary], today: [PlannedSession]) -> Int {
        if let planned = today.first(where: { $0.kind.activityKind == kind }), planned.minutes > 0 { return planned.minutes }
        if let last = logged.filter({ $0.kind == kind }).max(by: { $0.start < $1.start }), last.durationMinutes >= 5 {
            return last.durationMinutes
        }
        return 60
    }
}
