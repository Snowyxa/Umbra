import Foundation

/// Everything the Sleep Planner page shows, already turned into text.
/// Bedtime = wake time − time in bed − time to fall asleep (see `SleepPlanner`).
public struct SleepPlanState: Equatable, Sendable {
    /// "Go to bed at 23:10 to get 100% of the sleep you need."
    public var headline: String
    public var bedtime: String
    public var wakeTime: String
    /// "8:15"
    public var timeInBed: String
    public var goal: SleepGoal
    public var alarmIsOn: Bool
    /// "Exact time"
    public var alarmMode: String

    public static let minutesToFallAsleep = 15.0
    public static let typicalEfficiency = 0.9

    public static func make(
        wakeAt wake: Date,
        needHours: Double,
        goal: SleepGoal,
        alarmIsOn: Bool,
        timeZone: TimeZone,
        uses24Hour: Bool
    ) -> SleepPlanState {
        let inBedHours = SleepPlanner.timeInBed(needHours: needHours, goal: goal, efficiency: typicalEfficiency)
            + minutesToFallAsleep / 60
        let bedtime = wake.addingTimeInterval(-inBedHours * 3600)
        let bedText = Format.clock(bedtime, timeZone: timeZone, uses24Hour: uses24Hour)
        let percent = Int((goal.fraction * 100).rounded())
        return SleepPlanState(
            headline: "Go to bed at \(bedText) to get \(percent)% of the sleep you need.",
            bedtime: bedText,
            wakeTime: Format.clock(wake, timeZone: timeZone, uses24Hour: uses24Hour),
            timeInBed: Format.hoursMinutes(inBedHours),
            goal: goal,
            alarmIsOn: alarmIsOn,
            alarmMode: "Exact time"
        )
    }
}

public extension SleepGoal {
    /// What the goal means, in the words of the "Tomorrow I want to" button.
    var intent: String {
        switch self {
        case .peak: return "Peak"
        case .perform: return "Perform"
        case .getBy: return "Get by"
        }
    }

    /// The next goal when you tap the button.
    var next: SleepGoal {
        let all = SleepGoal.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }
}
