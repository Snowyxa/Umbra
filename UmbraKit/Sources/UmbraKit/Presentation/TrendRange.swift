import Foundation

/// How far back the Trends page looks. Half a year is shown as weeks: 180 bars are unreadable.
public enum TrendRange: Int, CaseIterable, Sendable {
    case week = 7, month = 30, halfYear = 180

    public var title: String {
        switch self {
        case .week: return "7 days"
        case .month: return "30 days"
        case .halfYear: return "6 months"
        }
    }

    public struct Point: Equatable, Sendable {
        public var date: Date
        public var value: Double
    }

    /// One point per day, or one per week (from Monday) with the average of its days. Oldest first.
    public func points(_ days: [DaySummary], calendar: Calendar, value: (DaySummary) -> Double?) -> [Point] {
        let all = days.compactMap { day in value(day).map { Point(date: day.day.startDate(in: calendar), value: $0) } }
            .sorted { $0.date < $1.date }
        guard self == .halfYear else { return all }
        let weeks = Dictionary(grouping: all) { point in
            let back = (calendar.component(.weekday, from: point.date) + 5) % 7
            return calendar.date(byAdding: .day, value: -back, to: point.date) ?? point.date
        }
        return weeks.compactMap { monday, points in
            Statistics.mean(points.map(\.value)).map { Point(date: monday, value: $0) }
        }
        .sorted { $0.date < $1.date }
    }
}
