import Foundation

/// One calendar day, independent of time of day. Used as the key for daily data.
public struct DayKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Midnight at the start of this day.
    public func startDate(in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
    }

    public func adding(days: Int, calendar: Calendar) -> DayKey {
        let shifted = calendar.date(byAdding: .day, value: days, to: startDate(in: calendar)) ?? startDate(in: calendar)
        return DayKey(shifted, calendar: calendar)
    }

    public func adding(months: Int, calendar: Calendar) -> DayKey {
        let shifted = calendar.date(byAdding: .month, value: months, to: startDate(in: calendar)) ?? startDate(in: calendar)
        return DayKey(shifted, calendar: calendar)
    }

    public var firstOfMonth: DayKey { DayKey(year: year, month: month, day: 1) }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public var description: String {
        let m = month < 10 ? "0\(month)" : "\(month)"
        let d = day < 10 ? "0\(day)" : "\(day)"
        return "\(year)-\(m)-\(d)"
    }
}

public enum Streak {
    /// Days in a row with data, ending today. If today has no data yet,
    /// the streak still counts up to yesterday, so it does not reset in the morning.
    public static func current(trackedDays: Set<DayKey>, today: DayKey, calendar: Calendar) -> Int {
        var cursor = trackedDays.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var count = 0
        while trackedDays.contains(cursor) {
            count += 1
            cursor = cursor.adding(days: -1, calendar: calendar)
        }
        return count
    }

    /// Longest run of tracked days ever.
    public static func longest(trackedDays: Set<DayKey>, calendar: Calendar) -> Int {
        var best = 0
        for day in trackedDays where !trackedDays.contains(day.adding(days: -1, calendar: calendar)) {
            var length = 1
            var cursor = day.adding(days: 1, calendar: calendar)
            while trackedDays.contains(cursor) {
                length += 1
                cursor = cursor.adding(days: 1, calendar: calendar)
            }
            best = max(best, length)
        }
        return best
    }
}
