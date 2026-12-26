import Foundation

/// Finished days, worked out once and kept on disk, so opening Umbra doesn't work out every day again.
///
/// A saved day is only used when everything it was made from is still the same (its `stamp`). A day is also
/// compared with the nights before it, so after the first day that changed, all later ones are worked out again.
public struct SavedDays: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public var day: DayKey
        /// nil: the band recorded something, but not enough for numbers.
        public var summary: DaySummary?
        public var stamp: String
    }

    /// As far back as Umbra Age looks. Fewer would mean working out months of days again at every launch.
    public static let maximumDays = UmbraAge.windowDays

    /// What counts for every day: the app version, your profile, the time zone.
    public var context: String
    /// Oldest first.
    public private(set) var entries: [Entry]

    /// A day can still change until the day after it is over too (that night is part of it).
    public static func isSettled(_ day: DayKey, now: Date, calendar: Calendar) -> Bool {
        day.adding(days: 2, calendar: calendar) <= DayKey(now, calendar: calendar)
    }

    /// - Parameters:
    ///   - summaries: the days worked out so far.
    ///   - recorded: every day with data from the band.
    ///   - changedFrom: a finished day whose data changed. Later days were still compared with its old numbers,
    ///     so nothing from around that day on is kept.
    public init(context: String, summaries: [DayKey: DaySummary?], recorded: Set<DayKey>, changedFrom: DayKey? = nil,
                now: Date, calendar: Calendar, stamp: (DayKey) -> String) {
        self.context = context
        let limit = changedFrom?.adding(days: -1, calendar: calendar)
        let days = recorded.filter { Self.isSettled($0, now: now, calendar: calendar) }.sorted().suffix(Self.maximumDays)
        var kept: [Entry] = []
        for day in days {
            if let limit, day >= limit { break }
            guard let summary = summaries[day] else {
                // Not worked out this time. What comes after a hole can't be trusted later.
                if kept.isEmpty { continue } else { break }
            }
            kept.append(Entry(day: day, summary: summary, stamp: stamp(day)))
        }
        entries = kept
    }

    /// The saved days that are still right.
    public func valid(context: String, recorded: Set<DayKey>, now: Date, calendar: Calendar, stamp: (DayKey) -> String) -> [Entry] {
        guard context == self.context, let first = entries.first?.day else { return [] }
        let byDay = Dictionary(entries.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        var result: [Entry] = []
        for day in recorded.sorted() where day >= first && Self.isSettled(day, now: now, calendar: calendar) {
            guard let entry = byDay[day], entry.stamp == stamp(day) else { break }
            result.append(entry)
        }
        return result
    }

    /// What your own entries and removals say around this day.
    public static func stamp(of log: ActivityLog, around day: DayKey, calendar: Calendar) -> String {
        let start = day.adding(days: -1, calendar: calendar).startDate(in: calendar)
        let end = day.adding(days: 2, calendar: calendar).startDate(in: calendar)
        func text(_ from: Date, _ to: Date) -> String { "\(from.timeIntervalSince1970)-\(to.timeIntervalSince1970)" }
        let own = log.manual.filter { $0.end > start && $0.start < end }.map { entry in
            "\(entry.id) \(entry.kind.rawValue) \(text(entry.start, entry.end))"
                + (entry.focus.map { " " + $0.map(\.rawValue).joined(separator: "+") } ?? "")
        }
        let removed = log.dismissed.filter { $0.end > start && $0.start < end }.map { text($0.start, $0.end) }
        return (own.sorted() + ["|"] + removed.sorted()).joined(separator: ",")
    }
}
