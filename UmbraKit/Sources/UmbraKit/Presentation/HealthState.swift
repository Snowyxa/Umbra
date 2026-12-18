import Foundation

/// The Health tab: live heart rate, calibration progress, the Health Monitor and the Stress Monitor.
public struct HealthState: Equatable, Sendable {
    public enum MetricStatus: Equatable, Sendable {
        /// Not enough nights yet to know what's normal for you.
        case calibrating
        case inRange
        case high
        case low
    }

    public struct Metric: Equatable, Sendable, Identifiable {
        /// "RESP"
        public var title: String
        /// "Respiratory rate"
        public var name: String
        /// "14.8" (skin temperature is shown as a difference: "+0.3")
        public var value: String
        /// "rpm"
        public var unit: String
        /// "Usually 14.2–15.6"
        public var range: String
        public var status: MetricStatus
        public var id: String { title }
    }

    public struct Calibration: Equatable, Sendable {
        public var nightsRecorded: Int
        public var nightsNeeded: Int
        /// 0…1
        public var progress: Double { nightsNeeded == 0 ? 1 : min(1, Double(nightsRecorded) / Double(nightsNeeded)) }
        public var isDone: Bool { nightsRecorded >= nightsNeeded }
        public var nightsLeft: Int { max(0, nightsNeeded - nightsRecorded) }
    }

    public struct Stress: Equatable, Sendable {
        /// "1.2"
        public var value: String
        /// "Low", "Medium", "High"
        public var level: String
        /// 0…3, for the colour
        public var score: Double?
        /// "20:48"
        public var time: String
    }

    /// Nights before the Health Monitor shows your ranges (user's request: a week).
    public static let monitorNights = 7
    /// Days before Umbra Age (the long-term picture) is ready.
    public static let umbraAgeDays = 21
    /// A value more than this many standard deviations from your normal is flagged.
    public static let flagDeviations = 2.0

    public var heartRate: String
    public var isLive: Bool
    public var monitor: Calibration
    public var umbraAge: Calibration
    public var metrics: [Metric]
    /// "5/5 within range", or "Calibrating"
    public var monitorSummary: String
    public var stress: Stress
    public var isDemo: Bool

    /// - Parameters:
    ///   - today: today's summary (the most recent night).
    ///   - history: earlier days, used as your normal. Any order.
    ///   - nightsRecorded: nights the band has recorded so far.
    ///   - minuteNow: minutes since midnight, so today's stress stops at "now".
    public static func make(
        liveHeartRate: Int?,
        today: DaySummary?,
        history: [DaySummary],
        nightsRecorded: Int,
        minuteNow: Int,
        uses24Hour: Bool
    ) -> HealthState {
        let monitor = Calibration(nightsRecorded: nightsRecorded, nightsNeeded: monitorNights)
        let umbraAge = Calibration(nightsRecorded: nightsRecorded, nightsNeeded: umbraAgeDays)

        let specs: [(String, String, String, (DaySummary) -> Double?, Int, Bool)] = [
            ("RESP", "Respiratory rate", "rpm", { $0.respiratoryRate }, 1, false),
            ("SPO₂", "Blood oxygen", "%", { $0.bloodOxygen }, 1, false),
            ("RHR", "Resting heart rate", "bpm", { $0.shownRestingHeartRate }, 0, false),
            ("HRV", "Heart rate variability", "ms", { $0.shownHRV }, 0, false),
            ("TEMP", "Skin temperature", "°C", { $0.skinTemperature }, 1, true)
        ]

        let metrics = specs.map { title, name, unit, read, decimals, isDifference in
            metric(
                title: title, name: name, unit: unit,
                today: today.flatMap(read),
                history: history.compactMap(read),
                decimals: decimals,
                showAsDifference: isDifference,
                calibrated: monitor.isDone
            )
        }

        let summary: String
        if !monitor.isDone {
            summary = "Calibrating"
        } else {
            let known = metrics.filter { $0.status != .calibrating }
            let fine = known.filter { $0.status == .inRange }.count
            summary = known.isEmpty ? "Calibrating" : "\(fine)/\(known.count) within range"
        }

        return HealthState(
            heartRate: liveHeartRate.map(String.init) ?? Format.missing,
            isLive: liveHeartRate != nil,
            monitor: monitor,
            umbraAge: umbraAge,
            metrics: metrics,
            monitorSummary: summary,
            stress: stress(today?.stress ?? [], minuteNow: minuteNow, uses24Hour: uses24Hour),
            isDemo: today?.isDemo ?? false
        )
    }

    static func metric(
        title: String, name: String, unit: String,
        today: Double?, history: [Double],
        decimals: Int, showAsDifference: Bool, calibrated: Bool
    ) -> Metric {
        func text(_ value: Double, signed: Bool = false) -> String {
            let number = String(format: "%.\(decimals)f", value)
            return signed && value >= 0 ? "+" + number : number
        }

        guard calibrated, let today, let mean = Statistics.mean(history), history.count >= 3 else {
            return Metric(title: title, name: name, value: Format.missing, unit: unit, range: "Calibrating", status: .calibrating)
        }

        // Your normal: average ± 2 standard deviations, never narrower than a small floor
        // so a very steady week doesn't flag tiny changes.
        let spread = max(Statistics.standardDeviation(history) ?? 0, minimumSpread(unit))
        let low = mean - flagDeviations * spread
        let high = mean + flagDeviations * spread
        let status: MetricStatus = today > high ? .high : (today < low ? .low : .inRange)

        if showAsDifference {
            return Metric(
                title: title, name: name,
                value: text(today - mean, signed: true), unit: unit,
                range: "From your baseline \(text(mean))\(unit)",
                status: status
            )
        }
        return Metric(
            title: title, name: name,
            value: text(today), unit: unit,
            range: "Usually \(text(max(0, low)))–\(text(high))",
            status: status
        )
    }

    /// Smallest spread used per unit, so normal night-to-night noise isn't flagged.
    static func minimumSpread(_ unit: String) -> Double {
        switch unit {
        case "rpm": return 0.3
        case "%": return 0.5
        case "bpm": return 1.5
        case "ms": return 5
        case "°C": return 0.15
        default: return 0
        }
    }

    static func stress(_ points: [StressPoint], minuteNow: Int, uses24Hour: Bool) -> Stress {
        guard let latest = points.filter({ $0.minuteOfDay <= minuteNow }).max(by: { $0.minuteOfDay < $1.minuteOfDay }) else {
            return Stress(value: Format.missing, level: "No reading yet", score: nil, time: "")
        }
        let hour = latest.minuteOfDay / 60
        let minute = latest.minuteOfDay % 60
        let time: String
        if uses24Hour {
            time = String(format: "%02d:%02d", hour, minute)
        } else {
            let h12 = hour % 12 == 0 ? 12 : hour % 12
            time = String(format: "%d:%02d", h12, minute) + (hour < 12 ? " AM" : " PM")
        }
        return Stress(
            value: String(format: "%.1f", latest.value),
            level: stressLevel(latest.value),
            score: latest.value,
            time: time
        )
    }

    /// 0–1 low, 1–2 medium, 2–3 high (the same bands the stress chart uses).
    public static func stressLevel(_ value: Double) -> String {
        switch value {
        case ..<1: return "Low"
        case ..<2: return "Medium"
        default: return "High"
        }
    }
}
