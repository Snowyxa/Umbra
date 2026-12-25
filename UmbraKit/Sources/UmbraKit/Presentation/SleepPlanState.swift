import Foundation

/// How the Sleep Planner looks. The numbers and buttons are the same in both.
public enum SleepPlannerStyle: String, Codable, CaseIterable, Sendable {
    /// Umbra's own: a meter with the Coach's animal asleep on it.
    case cat
    /// The first design: the night as one bar.
    case classic

    public var title: String { self == .cat ? "Meter" : "Classic" }
}

/// Everything the Sleep Planner page shows, already turned into text.
/// Bedtime = wake time − time in bed − time to fall asleep (see `SleepPlanner`).
public struct SleepPlanState: Equatable, Sendable {
    /// How the night will feel. The animal on the page shows it: tired, napping, or tucked in bed.
    public enum Rest: Equatable, Sendable {
        case short, good, full
    }

    /// "23:10", or "Now" when it has already passed.
    public var bedtime: String
    public var wakeTime: String
    /// "8:15"
    public var timeInBed: String
    /// How much of the sleep you need this night gives, 0 to 100. The meter fills up to here.
    public var percent: Int
    /// "8:01"
    public var sleepNeeded: String
    /// What tonight's need is made of: "+0:20 for today's training".
    public var needDetail: String
    public var goal: SleepGoal
    public var alarmIsOn: Bool

    /// The same bedtime as a moment, for the reminder. nil when it has already passed.
    public var bedtimeDate: Date?

    public var bedtimeHasPassed: Bool { bedtimeDate == nil }

    /// The plan in one sentence, for the classic page.
    public var headline: String {
        bedtimeHasPassed
            ? "Your bedtime has passed. Go to bed now to get about \(percent)% of the sleep you need."
            : "Go to bed at \(bedtime) to get \(percent)% of the sleep you need."
    }

    public var rest: Rest {
        switch percent {
        case ..<80: return .short
        case ..<95: return .good
        default: return .full
        }
    }

    public static let minutesToFallAsleep = 15.0
    public static let typicalEfficiency = 0.9

    public static func make(
        wakeAt wake: Date,
        need: SleepNeed,
        goal: SleepGoal,
        alarmIsOn: Bool,
        timeZone: TimeZone,
        uses24Hour: Bool,
        now: Date = Date()
    ) -> SleepPlanState {
        let needHours = need.total
        var inBedHours = SleepPlanner.timeInBed(needHours: needHours, goal: goal, efficiency: typicalEfficiency)
            + minutesToFallAsleep / 60
        var share = goal.fraction
        var bedtime: Date? = wake.addingTimeInterval(-inBedHours * 3600)
        // Bedtime already gone (but not the alarm): plan from now, with the sleep that is still possible.
        if let planned = bedtime, planned < now, wake > now {
            bedtime = nil
            inBedHours = wake.timeIntervalSince(now) / 3600
            let asleep = max(0, inBedHours - minutesToFallAsleep / 60) * typicalEfficiency
            share = needHours > 0 ? min(1, asleep / needHours) : 0
        }
        return SleepPlanState(
            bedtime: bedtime.map { Format.clock($0, timeZone: timeZone, uses24Hour: uses24Hour) } ?? "Now",
            wakeTime: Format.clock(wake, timeZone: timeZone, uses24Hour: uses24Hour),
            timeInBed: Format.hoursMinutes(inBedHours),
            percent: Int((share * 100).rounded()),
            sleepNeeded: Format.hoursMinutes(needHours),
            needDetail: detail(of: need),
            goal: goal,
            alarmIsOn: alarmIsOn,
            bedtimeDate: bedtime
        )
    }

    /// Only the parts that add at least a minute.
    private static func detail(of need: SleepNeed) -> String {
        func extra(_ hours: Double) -> String? {
            (hours * 60).rounded() >= 1 ? "+" + Format.hoursMinutes(hours) : nil
        }
        switch (extra(need.strain), extra(need.debt)) {
        case let (training?, missed?): return "\(training) training, \(missed) to catch up"
        case let (training?, nil): return "\(training) for today's training"
        case let (nil, missed?): return "\(missed) to catch up on sleep"
        case (nil, nil): return "What you usually need"
        }
    }
}
