import Foundation

/// Whether your last month makes you older or younger than your last half year does.
/// The same idea as WHOOP's Pace of Aging, on the same scale of −1× to 3×, with Umbra's own arithmetic:
///
/// 1. Umbra Age over the last 30 days, and over the last 180 days. Only habits both have.
/// 2. Same age: 1×, a year per year. Every year the last month adds or takes off moves it by 0.5×.
///
/// The 0.5 is a choice, not a measurement: it lets a clearly better or worse month use the whole scale.
public enum PaceOfAging {
    public static let recentDays = 30
    /// Nights in the last month, and before it: without both there's nothing to compare.
    static let recentNights = 21, earlierNights = 21
    static let perYear = 0.5
    public static let range = -1.0...3.0

    public struct Result: Equatable, Sendable {
        public var pace: Double
        /// The habit that changed it most, if one did.
        public var reason: String?

        public var text: String { String(format: "%.1f×", pace) }

        public var advice: String {
            let habit = reason.map { ", mostly \($0.lowercased())" } ?? ""
            if pace < 0.9 { return "Slower than your last 6 months\(habit)." }
            if pace > 1.1 { return "Faster than your last 6 months\(habit)." }
            return "The same as your last 6 months."
        }
    }

    public static func calculate(days: [DaySummary], age: Double, sex: Sex, now: Date, calendar: Calendar) -> Result? {
        let cutoff = calendar.date(byAdding: .day, value: -recentDays, to: now) ?? now
        let recent = days.filter { $0.day.startDate(in: calendar) >= cutoff }
        guard UmbraAge.nights(in: recent) >= recentNights,
              UmbraAge.nights(in: days) - UmbraAge.nights(in: recent) >= earlierNights,
              let month = UmbraAge.calculate(days: recent, age: age, sex: sex, now: now, calendar: calendar),
              let half = UmbraAge.calculate(days: days, age: age, sex: sex, now: now, calendar: calendar) else { return nil }
        let before = Dictionary(half.factors.map { ($0.name, $0.years) }, uniquingKeysWith: { first, _ in first })
        let changes = month.factors.compactMap { factor in before[factor.name].map { (name: factor.name, years: factor.years - $0) } }
        guard !changes.isEmpty else { return nil }
        let total = changes.reduce(0) { $0 + $1.years }
        let pace = ((1 + perYear * total) * 10).rounded() / 10
        // Only a habit that pushed the same way as the whole.
        let biggest = changes.filter { $0.years * total > 0 }.max { abs($0.years) < abs($1.years) }
        return Result(pace: Statistics.clamp(pace, range.lowerBound, range.upperBound),
                      reason: biggest.flatMap { abs($0.years) >= 0.1 ? $0.name : nil })
    }
}
