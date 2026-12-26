import Foundation

/// One line on Home's "My Dashboard", like WHOOP's: a number for today, an arrow, and your usual
/// value under it. Tap a line for a bar per day with the average drawn through it.
public enum DashboardMetric: String, Codable, CaseIterable, Sendable, Identifiable {
    case hrv
    case restingHeartRate
    case steps
    case hrZones13
    case hrZones45
    case strengthTime
    case vo2Max
    case calories
    case breathing
    case dayStrain
    case recovery
    case sleepHours
    case restorativeSleep
    case sleepPerformance
    case sleepEfficiency
    case sleepNeeded
    case timeInBed
    case bloodOxygen
    case skinTemperature

    public var id: String { rawValue }

    /// What a new user sees, in this order (WHOOP's default set).
    public static let defaults: [DashboardMetric] = [.hrv, .restingHeartRate, .steps, .hrZones13, .hrZones45, .strengthTime, .vo2Max, .calories]

    public enum Style: Sendable {
        /// Whole number, grouped: 7,531
        case integer
        /// One decimal: 14.2
        case decimal
        case percent
        /// Minutes shown as h:mm.
        case duration
    }

    public var title: String {
        switch self {
        case .hrv: return "Heart rate variability"
        case .restingHeartRate: return "Resting heart rate"
        case .steps: return "Steps"
        case .hrZones13: return "HR zones 1–3 (weekly)"
        case .hrZones45: return "HR zones 4–5 (weekly)"
        case .strengthTime: return "Strength activity time"
        case .vo2Max: return "VO₂ max"
        case .calories: return "Calories"
        case .breathing: return "Breathing rate"
        case .dayStrain: return "Day strain"
        case .recovery: return "Recovery"
        case .sleepHours: return "Hours of sleep"
        case .restorativeSleep: return "Restorative sleep (hours)"
        case .sleepPerformance: return "Sleep performance"
        case .sleepEfficiency: return "Sleep efficiency"
        case .sleepNeeded: return "Sleep needed"
        case .timeInBed: return "Time in bed"
        case .bloodOxygen: return "Blood oxygen"
        case .skinTemperature: return "Skin temperature"
        }
    }

    public var unit: String {
        switch self {
        case .hrv: return "ms"
        case .restingHeartRate: return "bpm"
        case .calories: return "kcal"
        case .breathing: return "rpm"
        case .skinTemperature: return "°C"
        case .vo2Max: return "ml/kg/min"
        default: return ""
        }
    }

    /// SF Symbol for the row.
    public var symbol: String {
        switch self {
        case .hrv: return "waveform.path.ecg"
        case .restingHeartRate: return "heart"
        case .steps: return "shoeprints.fill"
        case .hrZones13: return "heart.text.square"
        case .hrZones45: return "bolt.heart"
        case .strengthTime: return "dumbbell"
        case .vo2Max: return "lungs"
        case .calories: return "flame"
        case .breathing: return "wind"
        case .dayStrain: return "figure.run"
        case .recovery: return "battery.75percent"
        case .sleepHours, .sleepNeeded: return "moon"
        case .restorativeSleep: return "moon.zzz"
        case .sleepPerformance: return "moon.stars"
        case .sleepEfficiency: return "bed.double"
        case .timeInBed: return "clock"
        case .bloodOxygen: return "drop"
        case .skinTemperature: return "thermometer.medium"
        }
    }

    public var style: Style {
        switch self {
        case .steps, .calories, .hrv, .restingHeartRate, .vo2Max: return .integer
        case .breathing, .dayStrain, .skinTemperature: return .decimal
        case .recovery, .sleepPerformance, .sleepEfficiency, .bloodOxygen: return .percent
        case .hrZones13, .hrZones45, .strengthTime, .sleepHours, .restorativeSleep, .sleepNeeded, .timeInBed: return .duration
        }
    }

    /// Weekly metrics add up the last 7 days and compare with earlier weeks.
    public var isWeekly: Bool { self == .hrZones13 || self == .hrZones45 }

    /// Which way is good. nil when neither is (calories, breathing, temperature, sleep needed).
    public var higherIsBetter: Bool? {
        switch self {
        case .restingHeartRate: return false
        case .calories, .breathing, .skinTemperature, .sleepNeeded: return nil
        default: return true
        }
    }

    /// The value for one day. Durations are in minutes.
    public func value(in summary: DaySummary) -> Double? {
        switch self {
        case .hrv: return summary.shownHRV
        case .restingHeartRate: return summary.shownRestingHeartRate
        case .steps: return summary.steps.map(Double.init)
        case .hrZones13: return summary.zoneMinutes.map { Double($0.prefix(3).reduce(0, +)) }
        case .hrZones45: return summary.zoneMinutes.map { Double($0.dropFirst(3).reduce(0, +)) }
        case .strengthTime:
            let minutes = summary.activities.filter { $0.kind == .weightlifting }.map(\.durationMinutes).reduce(0, +)
            return Double(minutes)
        case .vo2Max: return summary.shownVO2Max
        case .calories: return summary.calories
        case .breathing: return summary.respiratoryRate
        case .dayStrain: return summary.dayStrain
        case .recovery: return summary.recovery
        case .sleepHours: return summary.sleepHours.map { $0 * 60 }
        case .restorativeSleep:
            guard let sleep = summary.sleep, let deep = sleep.deepMinutes, let rem = sleep.remMinutes else { return nil }
            return Double(deep + rem)
        case .sleepPerformance: return summary.sleepPerformance
        case .sleepEfficiency: return summary.sleep.map(\.efficiency)
        case .sleepNeeded: return summary.sleepNeedHours.map { $0 * 60 }
        case .timeInBed: return summary.sleep.map { Double($0.inBedMinutes) }
        case .bloodOxygen: return summary.bloodOxygen
        case .skinTemperature: return summary.skinTemperature
        }
    }

    public func format(_ value: Double?, locale: Locale) -> String {
        guard let value else { return Format.missing }
        switch style {
        case .integer: return Format.integer(value, locale: locale)
        case .decimal: return Format.oneDecimal(value)
        case .percent: return Format.percent(value)
        case .duration: return Format.hoursMinutes(value / 60)
        }
    }

    /// Settings may hold names from older or newer versions: keep the ones this version knows, once each.
    public static func clean(_ names: [String]) -> [DashboardMetric] {
        var seen = Set<DashboardMetric>()
        return names.compactMap(DashboardMetric.init(rawValue:)).filter { seen.insert($0).inserted }
    }
}

/// A dashboard line, ready to draw.
public struct DashboardRow: Equatable, Sendable, Identifiable {
    public enum Trend: Equatable, Sendable {
        case up, down, flat
    }

    public var metric: DashboardMetric
    public var value: String
    /// Your usual value: 30-day average, or the average of earlier weeks for weekly metrics.
    public var average: String
    public var trend: Trend?
    /// Today against your usual, with a sign: "+4" or "−0:35". nil when there's nothing to compare.
    public var change: String?
    /// true = the arrow points the good way, false = the bad way, nil = neither.
    public var isGood: Bool?
    public var id: String { metric.rawValue }

    /// Changes smaller than this share of the average count as flat.
    static let flatShare = 0.02

    /// `history`: days before today, newest first.
    public static func make(_ metric: DashboardMetric, today: DaySummary?, history: [DaySummary], locale: Locale) -> DashboardRow {
        let current: Double?
        let usual: Double?
        if metric.isWeekly {
            let all = [today].compactMap { $0 } + history
            current = today == nil ? nil : weekTotal(metric, all.prefix(7))
            let earlier = stride(from: 7, to: min(all.count, 35), by: 7).compactMap { weekTotal(metric, all.dropFirst($0).prefix(7)) }
            usual = Statistics.mean(earlier)
        } else {
            current = today.flatMap(metric.value(in:))
            usual = Statistics.mean(history.prefix(30).compactMap(metric.value(in:)))
        }

        var trend: Trend?
        var isGood: Bool?
        var change: String?
        if let current, let usual {
            let difference = current - usual
            let size = metric.format(abs(difference), locale: locale)
            change = size == metric.format(0, locale: locale) ? size : (difference > 0 ? "+" : "−") + size
            if abs(difference) <= abs(usual) * flatShare {
                trend = .flat
            } else {
                trend = difference > 0 ? .up : .down
                isGood = metric.higherIsBetter.map { $0 == (difference > 0) }
            }
        }
        // Still learning: how far it is takes the place of your usual value.
        let learning = metric == .vo2Max ? today?.calibration(Calibration.vo2MaxNights) : nil
        return DashboardRow(metric: metric, value: metric.format(current, locale: locale),
                            average: learning.flatMap { $0.isDone ? nil : $0.text } ?? metric.format(usual, locale: locale), trend: trend, change: change, isGood: isGood)
    }

    private static func weekTotal(_ metric: DashboardMetric, _ days: some Collection<DaySummary>) -> Double? {
        let values = days.compactMap(metric.value(in:))
        return values.isEmpty ? nil : values.reduce(0, +)
    }
}

/// One bar per day for a metric's detail page, oldest first, with the average of the days that have a value.
public struct MetricSeries: Equatable, Sendable {
    public struct Bar: Equatable, Sendable, Identifiable {
        public var day: DayKey
        public var value: Double?
        public var id: DayKey { day }
    }

    public var bars: [Bar]
    public var average: Double?
    public var highest: Bar?
    public var lowest: Bar?

    /// The `count` days ending on `last`, oldest first.
    public static func make(_ metric: DashboardMetric, endingOn last: DayKey, count: Int, calendar: Calendar,
                            summary: (DayKey) -> DaySummary?) -> MetricSeries {
        let bars = (0..<max(1, count)).reversed().map { back -> Bar in
            let day = last.adding(days: -back, calendar: calendar)
            return Bar(day: day, value: summary(day).flatMap(metric.value(in:)))
        }
        let filled = bars.filter { $0.value != nil }
        return MetricSeries(
            bars: bars,
            average: Statistics.mean(filled.compactMap(\.value)),
            highest: filled.max { $0.value! < $1.value! },
            lowest: filled.min { $0.value! < $1.value! }
        )
    }
}

/// Sleep and naps drawn as bands across the top of the stress chart, like WHOOP.
public enum StressBands {
    public struct Band: Equatable, Sendable {
        public var startMinute: Int
        public var endMinute: Int
        public var isNap: Bool
    }

    /// Rest periods that touch `day`, clipped to its 0–1440 minutes, earliest first.
    public static func make(day: DayKey, summary: DaySummary?, calendar: Calendar) -> [Band] {
        guard let summary else { return [] }
        let start = day.startDate(in: calendar)
        var periods: [(Date, Date, Bool)] = summary.activities.filter(\.kind.isRest).map { ($0.start, $0.end, $0.kind == .nap) }
        if let sleep = summary.sleep, !periods.contains(where: { !$0.2 && abs($0.0.timeIntervalSince(sleep.bedtime)) < 30 * 60 }) {
            periods.append((sleep.bedtime, sleep.wakeTime, false))
        }
        return periods.compactMap { from, to, nap in
            let a = max(0, Int(from.timeIntervalSince(start) / 60))
            let b = min(24 * 60, Int(to.timeIntervalSince(start) / 60))
            return b - a >= 5 ? Band(startMinute: a, endMinute: b, isNap: nap) : nil
        }
        .sorted { $0.startMinute < $1.startMinute }
    }
}

/// The hours across a stress chart. It ends at the last reading, not at "now", so there's no empty stretch
/// while the band's data is still coming in: the line just grows.
public struct StressAxis: Equatable, Sendable {
    /// Minutes of the day.
    public var start: Int
    public var end: Int
    /// The times written under the chart.
    public var labels: [Int]

    public static func make(points: [StressPoint], bands: [StressBands.Band]) -> StressAxis {
        let first = (points.map(\.minuteOfDay) + bands.map(\.startMinute)).min() ?? 0
        let start = min(23 * 60, max(0, first / 60 * 60))
        let last = (points.map(\.minuteOfDay) + bands.map(\.endMinute)).max() ?? 24 * 60
        // At least an hour wide, so the first reading of a day can be drawn.
        let end = min(24 * 60, max(last, start + 60))
        let span = end - start
        // Two times in between, on whole hours, when there is room for them.
        let labels = span > 3 * 60 ? [start, (start + span / 3) / 60 * 60, (start + 2 * span / 3) / 60 * 60, end] : [start, end]
        return StressAxis(start: start, end: end, labels: labels)
    }
}
