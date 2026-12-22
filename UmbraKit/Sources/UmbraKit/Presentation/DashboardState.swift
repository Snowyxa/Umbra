import Foundation

/// Everything the Home screen needs, already turned into text and fractions.
/// Screens stay "dumb": they only draw what this says.
public struct DashboardState: Equatable, Sendable {
    public struct Ring: Equatable, Sendable, Identifiable {
        public enum Kind: Equatable, Sendable {
            case sleep
            case recovery(RecoveryZone?)
            case strain
        }

        public var kind: Kind
        public var title: String
        public var value: String
        /// 0…1, how full the ring is drawn.
        public var fraction: Double
        public var id: String { title }
    }

    public struct Stat: Equatable, Sendable, Identifiable {
        public var title: String
        public var value: String
        public var unit: String
        public var id: String { title }
    }

    public var rings: [Ring]
    public var stats: [Stat]
    public var sleepLine: String
    public var isDemo: Bool
    public var hasData: Bool
    /// Why recovery is empty, or that it's still an early estimate. nil once it knows you.
    public var recoveryNote: String?

    static func recoveryNote(_ summary: DaySummary) -> String? {
        guard !summary.isDemo else { return nil }
        if summary.recovery != nil {
            guard let nights = summary.recoveryNights, nights < DayBuilder.recoveryCalibrationDays else { return nil }
            return "Early recovery estimate: \(nights) of \(DayBuilder.recoveryCalibrationDays) nights learned"
        }
        if summary.sleepHours == nil { return "Recovery needs a night's sleep with the band" }
        if summary.hrv == nil || summary.restingHeartRate == nil { return "No recovery: too few heartbeats recorded last night" }
        return "First night saved. Recovery starts after your next one"
    }

    public static func make(from summary: DaySummary?, locale: Locale) -> DashboardState {
        guard let summary else {
            return DashboardState(
                rings: [
                    Ring(kind: .sleep, title: "SLEEP", value: Format.missing, fraction: 0),
                    Ring(kind: .recovery(nil), title: "RECOVERY", value: Format.missing, fraction: 0),
                    Ring(kind: .strain, title: "STRAIN", value: Format.missing, fraction: 0)
                ],
                stats: emptyStats,
                sleepLine: "No sleep recorded",
                isDemo: false,
                hasData: false
            )
        }

        let rings = [
            Ring(kind: .sleep, title: "SLEEP", value: Format.percent(summary.sleepPerformance), fraction: fraction(summary.sleepPerformance, of: 100)),
            Ring(kind: .recovery(summary.recoveryZone), title: "RECOVERY", value: Format.percent(summary.recovery), fraction: fraction(summary.recovery, of: 100)),
            Ring(kind: .strain, title: "STRAIN", value: Format.oneDecimal(summary.dayStrain), fraction: fraction(summary.dayStrain, of: Strain.maximum))
        ]

        let stats = [
            Stat(title: "HRV", value: summary.shownHRV.map { "\(Int($0.rounded()))" } ?? Format.missing, unit: "ms"),
            Stat(title: "Resting HR", value: summary.shownRestingHeartRate.map { "\(Int($0.rounded()))" } ?? Format.missing, unit: "bpm"),
            Stat(title: "Breathing", value: Format.oneDecimal(summary.respiratoryRate), unit: "rpm"),
            Stat(title: "Steps", value: Format.integer(summary.steps.map { Double($0) }, locale: locale), unit: ""),
            Stat(title: "Calories", value: Format.integer(summary.calories, locale: locale), unit: "kcal"),
            Stat(title: "VO₂ max", value: summary.vo2Max.map { "\(Int($0.rounded()))" } ?? Format.missing, unit: "")
        ]

        let sleepLine: String
        if let slept = summary.sleepHours, let need = summary.sleepNeedHours {
            sleepLine = "\(Format.hoursMinutes(slept)) of \(Format.hoursMinutes(need)) needed"
        } else if let slept = summary.sleepHours {
            sleepLine = "\(Format.hoursMinutes(slept)) asleep"
        } else {
            sleepLine = "No sleep recorded"
        }

        return DashboardState(rings: rings, stats: stats, sleepLine: sleepLine, isDemo: summary.isDemo, hasData: true, recoveryNote: recoveryNote(summary))
    }

    private static var emptyStats: [Stat] {
        [("HRV", "ms"), ("Resting HR", "bpm"), ("Breathing", "rpm"), ("Steps", ""), ("Calories", "kcal"), ("VO₂ max", "")]
            .map { Stat(title: $0.0, value: Format.missing, unit: $0.1) }
    }

    static func fraction(_ value: Double?, of maximum: Double) -> Double {
        guard let value, maximum > 0 else { return 0 }
        return Statistics.clamp(value / maximum, 0, 1)
    }
}

/// The "Tonight's sleep" card: sundown and bedtime on the left, alarm on the right.
public struct SleepCardState: Equatable, Sendable {
    public var sundown: String
    public var bedtime: String
    public var alarmMode: String
    public var alarmTime: String
    public var alarmIsOn: Bool

    public static func make(
        sundown: Date?,
        alarm: Date?,
        alarmIsOn: Bool,
        needHours: Double?,
        goal: SleepGoal,
        timeZone: TimeZone,
        uses24Hour: Bool,
        now: Date = Date()
    ) -> SleepCardState {
        var bedtime: Date?
        if let alarm, let needHours {
            bedtime = SleepPlanner.recommendedBedtime(wakeAt: alarm, needHours: needHours, goal: goal)
        }
        // A bedtime that has already passed (with the alarm still ahead) means: go now.
        let bedPassed = bedtime.map { $0 < now } == true && alarm.map { $0 > now } == true
        return SleepCardState(
            sundown: Format.clock(sundown, timeZone: timeZone, uses24Hour: uses24Hour),
            bedtime: bedPassed ? "Now" : Format.clock(bedtime, timeZone: timeZone, uses24Hour: uses24Hour),
            alarmMode: alarmIsOn ? "Exact time" : "Alarm off",
            alarmTime: alarmIsOn ? Format.clock(alarm, timeZone: timeZone, uses24Hour: uses24Hour) : Format.missing,
            alarmIsOn: alarmIsOn
        )
    }
}
