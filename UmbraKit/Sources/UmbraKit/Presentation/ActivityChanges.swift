import Foundation

/// "Combine all those activities into one, it was weightlifting": several activities that were really one.
public struct CombineRequest: Equatable, Sendable {
    /// What it was, when you said so.
    public var kind: ActivitySummary.Kind?
    public var start: ClockTime?
    public var end: ClockTime?

    public init(kind: ActivitySummary.Kind? = nil, start: ClockTime? = nil, end: ClockTime? = nil) {
        self.kind = kind
        self.start = start
        self.end = end
    }

    /// nil when the message isn't about combining activities.
    public static func read(_ text: String) -> CombineRequest? {
        let lower = ActivityDialog.normalize(text)
        let words = ActivityDialog.words(lower)
        guard let first = words.first else { return nil }
        // "Should I combine these workouts?" asks for advice; "tomorrow" is a plan.
        if ["how", "what", "why", "when", "should", "is", "are", "do", "does", "don't"].contains(first) { return nil }
        // Plans, exercises and recipes can be combined too, but not by this.
        if ["tomorrow", "morgen", "plan", "week", "exercises", "recipe", "recipes", "ingredients"].contains(where: words.contains) { return nil }
        let verbs = ["combin", "merg", "samenvoeg", "samengevoegd"]
        let asks = words.contains { word in word == "join" || verbs.contains { word.hasPrefix($0) } }
            || lower.contains("put them together") || lower.contains("make them one") || lower.contains("make it one")
            || lower.contains("samen") && words.contains("voeg")
        guard asks else { return nil }
        let several = ["activities", "activiteiten", "workouts", "sessions", "trainings", "them", "these", "those", "all", "both", "everything",
                       "pieces", "parts", "alles"].contains(where: words.contains)
        guard several || lower.contains("into one") || lower.contains("one activity") || lower.contains("one workout") else { return nil }

        let said = ActivityDialog.read(text, expecting: nil)
        return CombineRequest(kind: said.kind == .activity ? nil : said.kind, start: said.start, end: said.end)
    }

    public struct Result: Equatable, Sendable {
        public var parts: [ActivitySummary]
        public var kind: ActivitySummary.Kind
        public var start: Date
        public var end: Date
    }

    /// Activities further apart than this were not one session.
    public static let longestGapMinutes = 45.0

    /// The activities it's about, from the recent ones. With times: the ones in that stretch. Without: the last
    /// group that lies close together. Nobody has to know the exact minutes, Umbra has them.
    public func resolve(in recent: [ActivitySummary], now: Date, calendar: Calendar) -> Result? {
        let sorted = recent.filter { !$0.kind.isRest }.sorted { $0.start < $1.start }
        var parts: [ActivitySummary] = []
        if start != nil, end != nil,
           case let .done(_, from, to) = ActivityDialog.next(ActivityDraft(kind: .weightlifting, start: start, end: end), now: now, calendar: calendar) {
            // Ten minutes of slack: people round.
            parts = sorted.filter { $0.isMostlyCovered(by: from.addingTimeInterval(-600), end: to.addingTimeInterval(600)) }
        }
        if parts.count < 2 {
            var groups: [[ActivitySummary]] = []
            for activity in sorted {
                if let end = groups.last?.map(\.end).max(), activity.start.timeIntervalSince(end) <= Self.longestGapMinutes * 60 {
                    groups[groups.count - 1].append(activity)
                } else {
                    groups.append([activity])
                }
            }
            parts = groups.last { $0.count > 1 } ?? []
        }
        guard parts.count > 1, let start = parts.map(\.start).min(), let end = parts.map(\.end).max() else { return nil }
        return Result(parts: parts, kind: kind ?? Self.mainKind(of: parts), start: start, end: end)
    }

    /// The sport that took the most time. A plain "Activity" only when nothing has a name.
    static func mainKind(of parts: [ActivitySummary]) -> ActivitySummary.Kind {
        var minutes: [ActivitySummary.Kind: Double] = [:]
        for part in parts where part.kind != .activity { minutes[part.kind, default: 0] += part.end.timeIntervalSince(part.start) }
        return minutes.max { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }?.key ?? .activity
    }
}

/// Finding the activity someone means, and moving it to new times.
public enum ActivityPicker {
    /// The one at that time ("the one at 14:46"), or the latest of that kind. "Activity" means any workout.
    public static func find(_ kind: ActivitySummary.Kind?, at time: ClockTime?, in recent: [ActivitySummary], calendar: Calendar) -> ActivitySummary? {
        let ofKind = recent.filter { kind == nil || $0.kind == kind || (kind == .activity && !$0.kind.isRest) }
        guard let time else { return ofKind.max { $0.end < $1.end } }
        // The time says more than the name: a detected workout is often just called "Activity".
        return closest(to: time, in: ofKind, calendar: calendar) ?? closest(to: time, in: recent, calendar: calendar)
    }

    /// The workout Umbra already found that this is about: "I trained shoulders for 2 hours". Then nobody has to say when.
    /// Only when there's one it can be. `day` holds the workouts of the day it's about.
    public static func meant(by draft: ActivityDraft, in day: [ActivitySummary]) -> ActivitySummary? {
        guard let kind = draft.kind, kind != .activity, !kind.isRest, draft.start == nil, draft.end == nil else { return nil }
        let matches = day.filter { found in
            guard !found.kind.isRest else { return false }
            // People round, and count changing clothes.
            if let said = draft.durationMinutes, abs(found.durationMinutes - said) > max(20, said * 2 / 5) { return false }
            let isSameKind = found.kind == kind || found.kind.isLifting && kind.isLifting
            if found.wasAutoDetected { return isSameKind || found.kind == .activity }
            // Your own entry: only to add what you trained.
            let marked = Set((found.focus ?? []).map(\.part))
            return isSameKind && kind.isLifting && !draft.focus.isEmpty && (marked.isEmpty || draft.focus.contains { marked.contains($0.part) })
        }
        return matches.count == 1 ? matches.first : nil
    }

    private static func closest(to time: ClockTime, in list: [ActivitySummary], calendar: Calendar) -> ActivitySummary? {
        let scored = list.compactMap { activity -> (activity: ActivitySummary, distance: Double)? in
            guard let said = nearest(time, to: activity.start, calendar: calendar) else { return nil }
            let distance = abs(said.timeIntervalSince(activity.start))
            guard distance <= 1800 || (said >= activity.start && said <= activity.end) else { return nil }
            return (activity, distance)
        }
        return scored.min { $0.distance == $1.distance ? $0.activity.end > $1.activity.end : $0.distance < $1.distance }?.activity
    }

    /// New start and/or end for an activity. What you don't mention stays. nil when it doesn't fit together.
    public static func times(of original: ActivitySummary, start: ClockTime?, end: ClockTime?, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        let from = start.flatMap { nearest($0, to: original.start, calendar: calendar) } ?? original.start
        let to = end.flatMap { nearest($0, to: original.end, calendar: calendar) } ?? original.end
        let minutes = to.timeIntervalSince(from) / 60
        guard minutes >= 5, minutes <= 1440, to <= now.addingTimeInterval(600) else { return nil }
        return (from, to)
    }

    /// The moment nearest to `date` that the clock showed this time.
    static func nearest(_ time: ClockTime, to date: Date, calendar: Calendar) -> Date? {
        var moments: [Date] = []
        for hour in time.possibleHours where hour < 24 {
            for offset in -1...1 {
                if let day = calendar.date(byAdding: .day, value: offset, to: date),
                   let moment = calendar.date(bySettingHour: hour, minute: time.minute, second: 0, of: day) { moments.append(moment) }
            }
        }
        return moments.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
    }
}
