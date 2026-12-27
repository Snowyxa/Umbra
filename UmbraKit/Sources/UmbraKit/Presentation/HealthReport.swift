import Foundation

/// The numbers of the health report (a PDF you can take to a doctor or trainer): your last 30 or 180 days,
/// against the same number of days before them.
public struct HealthReport: Equatable, Sendable {
    public struct Line: Equatable, Sendable, Identifiable {
        public var title: String
        public var average: String
        public var range: String
        /// "+3 ms", or nil when there's too little to compare with.
        public var change: String?
        public var days: Int
        public var id: String { title }
    }

    public var period: String
    public var lines: [Line]
    /// Hours trained and how often.
    public var training: String

    /// Days with a number, in both halves, before a change is shown.
    static let comparable = 7

    private struct Metric {
        let title: String, unit: String, digits: Int
        let value: (DaySummary) -> Double?
    }

    private static let metrics: [Metric] = [
        Metric(title: "Resting heart rate", unit: "bpm", digits: 0) { $0.restingHeartRate },
        Metric(title: "Heart rate variability", unit: "ms", digits: 0) { $0.hrv },
        Metric(title: "Breathing rate", unit: "/min", digits: 1) { $0.respiratoryRate },
        // No blood oxygen: a doctor may read this, and that number is experimental.
        Metric(title: "Skin temperature", unit: "°C", digits: 1) { $0.skinTemperature },
        Metric(title: "Sleep", unit: "h", digits: 1) { $0.sleepHours },
        Metric(title: "Recovery", unit: "%", digits: 0) { $0.recovery },
        Metric(title: "Day strain", unit: "", digits: 1) { $0.dayStrain },
        Metric(title: "VO₂ max (estimate)", unit: "", digits: 0) { $0.vo2Max },
        Metric(title: "Steps", unit: "", digits: 0) { $0.steps.map(Double.init) }
    ]

    /// - Parameter days: any order, at least twice the length for a comparison. Demo days never count.
    public static func make(days: [DaySummary], length: Int, today: DayKey, calendar: Calendar) -> HealthReport {
        let start = today.adding(days: 1 - length, calendar: calendar)
        let earlier = start.adding(days: -length, calendar: calendar)
        let real = days.filter { !$0.isDemo && $0.day <= today }
        let now = real.filter { $0.day >= start }, before = real.filter { $0.day >= earlier && $0.day < start }
        let lines = metrics.compactMap { metric -> Line? in
            let values = now.compactMap(metric.value)
            guard let mean = Statistics.mean(values), let low = values.min(), let high = values.max() else { return nil }
            let old = before.compactMap(metric.value)
            var change: String?
            if values.count >= comparable, old.count >= comparable, let past = Statistics.mean(old) {
                change = text(mean - past, metric, signed: true)
            }
            return Line(title: metric.title, average: text(mean, metric), range: "\(text(low, metric, unit: false)) – \(text(high, metric, unit: false))",
                        change: change, days: values.count)
        }
        let workouts = now.flatMap(\.activities).filter(TrainedWeek.isWorkout)
        let minutes = workouts.reduce(0) { $0 + $1.durationMinutes }
        return HealthReport(period: "\(start) to \(today)", lines: lines,
                            training: "\(workouts.count) workouts, \(TrainedWeek.length(minutes)) in total")
    }

    private static func text(_ value: Double, _ metric: Metric, signed: Bool = false, unit: Bool = true) -> String {
        let number = String(format: signed ? "%+.\(metric.digits)f" : "%.\(metric.digits)f", value)
        return unit && !metric.unit.isEmpty ? "\(number) \(metric.unit)" : number
    }
}
