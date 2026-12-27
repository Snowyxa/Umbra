import Foundation

/// The Health tab: calibration progress, the Health Monitor and the Stress Monitor.
public struct HealthState: Equatable, Sendable {
    public enum MetricStatus: Equatable, Sendable {
        /// Not enough nights yet to know what's normal for you.
        case calibrating
        case inRange
        case high
        case low
        /// Your normal is known, but last night has no value.
        case noReading
        /// Umbra never read this from the band (some bands don't measure blood oxygen).
        case unavailable
        /// Shown, but never judged: nobody has proven yet that the number is right (blood oxygen).
        case experimental

        /// There's a verdict.
        public var isKnown: Bool { self == .inRange || self == .high || self == .low }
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

    public typealias Calibration = UmbraKit.Calibration

    public struct Stress: Equatable, Sendable {
        /// "1.2"
        public var value: String
        /// "Low", "Medium", "High"
        public var level: String
        /// 0…3, for the colour
        public var score: Double?
        /// "20:48", or "2 of 4 nights" while calibrating
        public var time: String
        public var isCalibrating = false
    }

    /// A value more than this many standard deviations from your normal is flagged.
    public static let flagDeviations = 2.0

    public var monitor: Calibration
    public var umbraAge: Calibration
    public var metrics: [Metric]
    /// "5/5 within range", "4 of 7 nights" while calibrating, or "No reading last night"
    public var monitorSummary: String
    public var stress: Stress
    public var isDemo: Bool

    /// - Parameters:
    ///   - today: today's summary (the most recent night).
    ///   - history: earlier days, used as your normal. Any order.
    ///   - umbraAgeNights: nights recorded in the long run (the history here is only a month).
    ///   - minuteNow: minutes since midnight, so today's stress stops at "now".
    public static func make(
        today: DaySummary?,
        history: [DaySummary],
        umbraAgeNights: Int = 0,
        minuteNow: Int,
        uses24Hour: Bool
    ) -> HealthState {
        // Nights with a resting heart rate, last night included.
        let nights = ([today].compactMap { $0 } + history).filter { $0.restingHeartRate != nil }.count
        let monitor = Calibration(nightsRecorded: nights, nightsNeeded: Calibration.monitorNights)
        let umbraAge = Calibration(nightsRecorded: umbraAgeNights, nightsNeeded: Calibration.umbraAgeNights)

        let specs: [(String, String, String, (DaySummary) -> Double?, Int, Bool)] = [
            ("RESP", "Respiratory rate", "rpm", { $0.respiratoryRate }, 1, false),
            ("SPO₂", "Blood oxygen", "%", { $0.bloodOxygen }, 1, false),
            ("RHR", "Resting heart rate", "bpm", { $0.restingHeartRate }, 0, false),
            ("HRV", "Heart rate variability", "ms", { $0.hrv }, 0, false),
            ("TEMP", "Skin temperature", "°C", { $0.skinTemperature }, 1, true)
        ]

        let metrics = specs.map { title, name, unit, read, decimals, isDifference in
            metric(
                title: title, name: name, unit: unit,
                today: today.flatMap(read),
                history: history.compactMap(read),
                decimals: decimals,
                showAsDifference: isDifference
            )
        }

        let summary: String
        if !monitor.isDone {
            summary = monitor.text
        } else {
            let known = metrics.filter(\.status.isKnown)
            let fine = known.filter { $0.status == .inRange }.count
            summary = known.isEmpty ? "No reading last night" : "\(fine)/\(known.count) within range"
        }

        return HealthState(
            monitor: monitor,
            umbraAge: umbraAge,
            metrics: metrics,
            monitorSummary: summary,
            stress: stress(today?.stressLine ?? [], minuteNow: minuteNow, uses24Hour: uses24Hour,
                           calibration: today?.calibration(Calibration.stressNights)),
            isDemo: today?.isDemo ?? false
        )
    }

    static func metric(
        title: String, name: String, unit: String,
        today: Double?, history: [Double],
        decimals: Int, showAsDifference: Bool
    ) -> Metric {
        func text(_ value: Double, signed: Bool = false) -> String {
            let number = String(format: "%.\(decimals)f", value)
            return signed && value >= 0 ? "+" + number : number
        }

        // Counted per number: a night can miss one of them.
        let calibration = Calibration(nightsRecorded: history.count + (today == nil ? 0 : 1), nightsNeeded: Calibration.monitorNights)
        if calibration.nightsRecorded == 0, title == "SPO₂" {
            return Metric(title: title, name: name, value: Format.missing, unit: unit, range: "Not available yet", status: .unavailable)
        }
        if title == "SPO₂", let today {
            return Metric(title: title, name: name, value: text(today), unit: unit, range: "Experimental", status: .experimental)
        }
        guard calibration.isDone, let mean = Statistics.mean(history) else {
            // Last night's number is already real. Only what's normal for you isn't known yet.
            return Metric(title: title, name: name, value: today.map { text($0) } ?? Format.missing, unit: unit,
                          range: calibration.text, status: .calibrating)
        }
        guard let today else {
            return Metric(title: title, name: name, value: Format.missing, unit: unit, range: "No reading last night", status: .noReading)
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

    static func stress(_ points: [StressPoint], minuteNow: Int, uses24Hour: Bool, calibration: Calibration? = nil) -> Stress {
        if let calibration, !calibration.isDone {
            return Stress(value: Format.missing, level: "Calibrating", score: nil, time: calibration.text, isCalibrating: true)
        }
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
