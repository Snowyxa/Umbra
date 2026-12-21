import Foundation

/// How your body changes over weeks, next to how much you trained and ate.
///
/// Big picture: one weigh-in says little (water and food move it 1–2 kg a day). So Umbra looks at the
/// slope through all of them. That slope also says how much you eat against what you burn:
/// 1 kg of body weight is worth about 7,700 kcal, so 0.1 kg a week up ≈ 110 kcal a day extra.
public enum BodyTrend {
    public static let kcalPerKg = 7700.0

    public struct Point: Equatable, Sendable, Identifiable {
        public var date: Date
        public var weightKg: Double
        /// The smooth line: follows the weigh-ins slowly, so one odd day hardly moves it.
        public var smoothKg: Double
        public var id: Date { date }
    }

    /// Smoothing time: a weigh-in from a week ago still counts for about a third.
    static let smoothingDays = 7.0

    /// Weigh-ins oldest first, with the smooth line.
    public static func points(_ weighIns: [WeighIn]) -> [Point] {
        var result: [Point] = []
        for entry in weighIns.sorted(by: { $0.date < $1.date }) {
            guard let last = result.last else {
                result.append(Point(date: entry.date, weightKg: entry.weightKg, smoothKg: entry.weightKg))
                continue
            }
            let days = max(0, entry.date.timeIntervalSince(last.date) / 86400)
            let share = 1 - exp(-max(days, 0.5) / smoothingDays)
            result.append(Point(date: entry.date, weightKg: entry.weightKg,
                                smoothKg: last.smoothKg + share * (entry.weightKg - last.smoothKg)))
        }
        return result
    }

    /// Kilograms per week: the straight line that fits the weigh-ins of the last `days` best.
    /// Needs 3 weigh-ins spread over at least a week.
    public static func weeklyChange(_ weighIns: [WeighIn], now: Date, days: Double = 28,
                                    value: (WeighIn) -> Double? = { $0.weightKg }) -> Double? {
        let samples = weighIns.filter { $0.date <= now && now.timeIntervalSince($0.date) <= days * 86400 }
            .compactMap { entry in value(entry).map { (x: entry.date.timeIntervalSince(now) / 86400, y: $0) } }
        guard samples.count >= 3, let first = samples.map(\.x).min(), let last = samples.map(\.x).max(), last - first >= 7,
              let meanX = Statistics.mean(samples.map(\.x)), let meanY = Statistics.mean(samples.map(\.y)) else { return nil }
        let spread = samples.reduce(0) { $0 + ($1.x - meanX) * ($1.x - meanX) }
        guard spread > 0 else { return nil }
        return samples.reduce(0) { $0 + ($1.x - meanX) * ($1.y - meanY) } / spread * 7
    }

    /// What you eat minus what you burn, in kcal a day, from the weight slope.
    public static func dailyBalance(weeklyChangeKg: Double) -> Double {
        weeklyChangeKg * kcalPerKg / 7
    }

    // MARK: Week by week

    public struct Week: Equatable, Sendable, Identifiable {
        /// First day of the 7 days.
        public var start: DayKey
        public var trainingMinutes: Int
        public var meals: Int
        /// Averages of that week's weigh-ins.
        public var weightKg: Double?
        public var fatKg: Double?
        public var muscleKg: Double?
        /// Against the last earlier week that has a weigh-in.
        public var weightChange: Double?
        public var id: DayKey { start }
    }

    /// The last `count` blocks of 7 days ending today, oldest first.
    public static func weeks(_ weighIns: [WeighIn], today: DayKey, count: Int, calendar: Calendar,
                             trainingMinutes: (DayKey) -> Int, meals: (DayKey) -> Int) -> [Week] {
        var byDay: [DayKey: [WeighIn]] = [:]
        for entry in weighIns { byDay[DayKey(entry.date, calendar: calendar), default: []].append(entry) }
        var result: [Week] = []
        var lastWeight: Double?
        for back in (0..<max(1, count)).reversed() {
            let start = today.adding(days: -(back * 7 + 6), calendar: calendar)
            let days = (0..<7).map { start.adding(days: $0, calendar: calendar) }
            let entries = days.flatMap { byDay[$0] ?? [] }
            let weight = Statistics.mean(entries.map(\.weightKg))
            result.append(Week(
                start: start,
                trainingMinutes: days.reduce(0) { $0 + trainingMinutes($1) },
                meals: days.reduce(0) { $0 + meals($1) },
                weightKg: weight,
                fatKg: Statistics.mean(entries.compactMap { $0.composition.fatKg(weightKg: $0.weightKg) }),
                muscleKg: Statistics.mean(entries.compactMap { $0.composition.muscleKg(weightKg: $0.weightKg) }),
                weightChange: weight.flatMap { now in lastWeight.map { now - $0 } }
            ))
            if let weight { lastWeight = weight }
        }
        return result
    }

    public struct Comparison: Equatable, Sendable {
        /// Average weight change in the weeks you trained more than your own average, and in the lighter ones.
        public var busyWeeks: Double
        public var lightWeeks: Double
        public var averageMinutes: Int
    }

    /// Weeks with more training against weeks with less. Needs 2 of each, or it would just be chance.
    public static func comparison(_ weeks: [Week]) -> Comparison? {
        let known = weeks.filter { $0.weightChange != nil }
        guard let average = Statistics.mean(known.map { Double($0.trainingMinutes) }) else { return nil }
        let busy = known.filter { Double($0.trainingMinutes) > average }.compactMap(\.weightChange)
        let light = known.filter { Double($0.trainingMinutes) <= average }.compactMap(\.weightChange)
        guard busy.count >= 2, light.count >= 2, let a = Statistics.mean(busy), let b = Statistics.mean(light) else { return nil }
        return Comparison(busyWeeks: a, lightWeeks: b, averageMinutes: Int(average.rounded()))
    }
}
