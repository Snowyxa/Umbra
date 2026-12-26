import Foundation

/// The gym days you go through one after the other, like chest, back, shoulders. Nothing is tied to a weekday: what you did
/// longest ago is next. Skip one, or do another first, and the order follows what you really did.
public struct GymRotation: Equatable, Sendable {
    public struct Day: Equatable, Identifiable, Sendable {
        public let focus: GymFocus
        /// "Chest + triceps"
        public let title: String
        /// The exercises of your last times, or a start for the first time.
        public let lifts: [String]
        /// nil: not done yet.
        public let daysAgo: Int?
        public var id: GymFocus { focus }

        public var lastText: String {
            guard let daysAgo else { return "First time" }
            switch daysAgo {
            case ...0: return "Done today"
            case 1: return "Last time yesterday"
            default: return "Last time \(daysAgo) days ago"
            }
        }
    }

    /// Next up first. Never empty.
    public let days: [Day]
    /// What a day's gym session was, by the sets you logged or else what you marked.
    public let titles: [DayKey: String]

    /// Where everybody starts, until there are enough sessions to know better.
    public static let starters: [GymFocus] = [.chest, .back, .shoulders]
    /// How far back your last session looks for the others.
    static let windowDays = 42
    /// From this many sessions on, only what you did at least twice is part of the order.
    static let sessionsToKnow = 6
    /// An exercise you left out this many times in a row isn't suggested anymore. The name of a day follows the same sessions.
    static let sessionsForLifts = 3
    /// A day you passed over for this many sessions (or two rounds of what you do now, if that's more) isn't one of your days anymore.
    static let sessionsToForget = 6
    /// A small muscle is in the name from this many sets on.
    static let setsForName = 2

    private struct Session {
        let day: DayKey
        let focus: GymFocus
        /// What else you trained: "triceps" on a chest day.
        let extras: [GymFocus]
        let lifts: [String]
    }

    public static func make(log: StrengthLog, workouts: [ActivitySummary], today: DayKey, calendar: Calendar) -> GymRotation {
        var logged: [DayKey: [StrengthLog.Entry]] = [:]
        for entry in log.entries where entry.day <= today { logged[entry.day, default: []].append(entry) }
        var sessions: [DayKey: Session] = [:]
        var titles: [DayKey: String] = [:]
        for workout in workouts where workout.kind.isLifting {
            guard let marked = workout.focus, !marked.isEmpty else { continue }
            let day = workout.day(calendar: calendar)
            guard day <= today, let focus = focus(of: Dictionary(marked.map { ($0.part, 1) }, uniquingKeysWith: max)) else { continue }
            let extras = extras(focus, sets: Dictionary(marked.map { ($0, 1) }, uniquingKeysWith: max))
            sessions[day] = Session(day: day, focus: focus, extras: extras, lifts: [])
            titles[day] = title(focus, extras: extras)
        }
        for (day, entries) in logged {
            var sets: [GymFocus: Int] = [:]
            for entry in entries {
                if let lift = LiftLibrary.lift(entry.liftID) { sets[lift.muscle, default: 0] += entry.sets.count }
            }
            guard let focus = focus(of: Dictionary(sets.map { ($0.key.part, $0.value) }, uniquingKeysWith: +)) else { continue }
            let extras = extras(focus, sets: sets.filter { $0.value >= setsForName })
            sessions[day] = Session(day: day, focus: focus, extras: extras, lifts: entries.map(\.liftID))
            titles[day] = title(focus, extras: extras)
        }

        let newest = sessions.values.sorted { $0.day > $1.day }
        // Counted back from your last session, so a holiday or being ill doesn't make it forget you.
        let from = newest.first?.day.adding(days: -windowDays, calendar: calendar)
        let recent = newest.filter { session in from.map { session.day >= $0 } ?? false }
        var times: [GymFocus: Int] = [:]
        for session in recent { times[session.focus, default: 0] += 1 }
        // Started training differently: the old days go, without waiting until they're out of the window.
        let forget = max(sessionsToForget, 2 * Set(recent.prefix(sessionsToForget).map(\.focus)).count)
        let current = Set(recent.prefix(forget).map(\.focus))
        var part = Set(times.filter { recent.count < sessionsToKnow || $0.value >= 2 && current.contains($0.key) }.keys)
        if recent.count < sessionsToKnow || part.isEmpty { part.formUnion(starters) }

        let order = starters + GymFocus.allCases.filter { !starters.contains($0) }
        let days = order.filter(part.contains).map { focus -> Day in
            let done = newest.filter { $0.focus == focus }
            // Today only counts when it's all there is: the page shouldn't change while you're busy.
            let earlier = done.filter { $0.day < today }
            return Day(focus: focus, title: title(focus, extras: usualExtras(focus, sessions: earlier.isEmpty ? done : earlier)),
                       lifts: lifts(for: focus, sessions: earlier),
                       daysAgo: done.first.map { max(0, calendar.dateComponents([.day], from: $0.day.startDate(in: calendar), to: today.startDate(in: calendar)).day ?? 0) })
        }
        let sorted = days.enumerated().sorted { first, second in
            let a = first.element.daysAgo ?? .max, b = second.element.daysAgo ?? .max
            return a == b ? first.offset < second.offset : a > b
        }
        return GymRotation(days: sorted.map(\.element), titles: titles)
    }

    /// The last session's exercises in the order you did them, then the ones you only skipped lately.
    private static func lifts(for focus: GymFocus, sessions: [Session]) -> [String] {
        var seen: Set<String> = []
        let own = sessions.filter { !$0.lifts.isEmpty }.prefix(sessionsForLifts).flatMap(\.lifts).filter { seen.insert($0).inserted }
        return own.isEmpty ? starterLifts(focus) : own
    }

    /// What a session was, from the sets every part got. Half of the sets or more names the day; else it was a mix.
    static func focus(of sets: [GymFocus: Int]) -> GymFocus? {
        if sets[.fullBody] != nil || sets[.upper] != nil && sets[.lower] != nil { return .fullBody }
        if sets[.upper] != nil { return .upper }
        let big: [GymFocus] = [.chest, .back, .shoulders, .lower]
        let total = big.reduce(0) { $0 + (sets[$1] ?? 0) }
        guard total > 0 else { return sets[.arms] != nil ? .arms : sets[.core] != nil ? .core : nil }
        // Equal: the first one of the list.
        let most = big.map { sets[$0] ?? 0 }.max() ?? 0
        if most * 2 >= total { return big.first { sets[$0] == most } }
        return sets[.lower] == nil ? .upper : .fullBody
    }

    /// The most a name has room for.
    private static let mostExtras = 2

    /// What else a session trained, most sets first. Only a chest, back or shoulder day has something with it.
    static func extras(_ focus: GymFocus, sets: [GymFocus: Int]) -> [GymFocus] {
        guard starters.contains(focus) else { return [] }
        let small = sets.keys.contains { $0.part == .arms && $0 != .arms }
        let order = GymFocus.allCases.filter { $0 != focus && $0 != .upper && $0 != .fullBody && !($0 == .arms && small) && sets[$0] != nil }
        let sorted = order.enumerated().sorted { first, second in
            let a = sets[first.element] ?? 0, b = sets[second.element] ?? 0
            return a == b ? first.offset < second.offset : a > b
        }
        return Array(sorted.map(\.element).prefix(mostExtras))
    }

    /// What you mostly do with it, from your last sessions (newest first). Leave forearms out and they leave the name.
    private static func usualExtras(_ focus: GymFocus, sessions: [Session]) -> [GymFocus] {
        let recent = sessions.prefix(sessionsForLifts).map(\.extras)
        guard let newest = recent.first else {
            return extras(focus, sets: Dictionary(starterLifts(focus).compactMap { LiftLibrary.lift($0)?.muscle }.map { ($0, 1) }, uniquingKeysWith: +))
        }
        var seen: Set<GymFocus> = []
        let usual = recent.flatMap { $0 }.filter { seen.insert($0).inserted }.filter { extra in
            let times = recent.filter { $0.contains(extra) }.count * 2
            return times > recent.count || times == recent.count && newest.contains(extra)
        }
        return Array(usual.prefix(mostExtras))
    }

    /// "Back + biceps"
    static func title(_ focus: GymFocus, extras: [GymFocus]) -> String {
        switch focus {
        case .lower: return "Legs"
        case .upper: return "Upper body"
        default: return ([focus.title] + extras.map { $0 == .lower ? "legs" : $0.title.lowercased() }).joined(separator: " + ")
        }
    }

    static func starterLifts(_ focus: GymFocus) -> [String] {
        switch focus {
        case .chest: return ["bench-press", "incline-db-bench", "cable-fly", "triceps-pushdown", "overhead-triceps"]
        case .back: return ["lat-pulldown", "cable-row", "barbell-row", "biceps-curl", "hammer-curl"]
        case .shoulders: return ["db-shoulder-press", "rear-delt-fly", "lateral-raise", "face-pull"]
        case .lower: return ["squat", "romanian-deadlift", "leg-press", "leg-curl", "standing-calf-raise"]
        case .rearDelts: return ["rear-delt-fly", "face-pull"]
        case .arms: return ["biceps-curl", "triceps-pushdown", "hammer-curl", "overhead-triceps", "wrist-curl"]
        case .biceps: return ["biceps-curl", "hammer-curl"]
        case .triceps: return ["triceps-pushdown", "overhead-triceps"]
        case .forearms: return ["wrist-curl", "reverse-wrist-curl"]
        case .core: return ["cable-crunch", "hanging-leg-raise", "wood-chop"]
        case .upper: return ["bench-press", "barbell-row", "db-shoulder-press", "lat-pulldown", "biceps-curl", "triceps-pushdown"]
        case .fullBody: return ["squat", "bench-press", "barbell-row", "romanian-deadlift", "db-shoulder-press"]
        }
    }
}

/// The gym session you're in: from the first set until you tap Finish, also when iOS closed Umbra in between.
public struct ActiveGym: Codable, Equatable, Sendable {
    /// nil: something else than one of your gym days.
    public var focus: GymFocus?
    /// The day on screen when it started: the sets are saved under it, also after midnight.
    public var day: DayKey
    public var start: Date
    public var lastSet: Date

    /// Longest warm-up that counts from opening the page. Opening it at home and lifting an hour later isn't training for an hour.
    static let longestWarmUp: TimeInterval = 15 * 60
    /// A session without a set for this long is over, whether you tapped Finish or not.
    static let timeout: TimeInterval = 3 * 3600

    public init(focus: GymFocus?, day: DayKey, opened: Date, firstSet: Date) {
        self.focus = focus
        self.day = day
        start = max(min(opened, firstSet), firstSet.addingTimeInterval(-Self.longestWarmUp))
        lastSet = firstSet
    }

    public func isGoing(at now: Date) -> Bool { now.timeIntervalSince(lastSet) < Self.timeout }

    /// Forgot to tap Finish? It ended ten minutes after your last set.
    public func end(finishedAt now: Date) -> Date { max(lastSet, min(now, lastSet.addingTimeInterval(10 * 60))) }
}
