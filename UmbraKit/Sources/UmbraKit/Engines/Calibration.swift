import Foundation

/// How far Umbra is with learning you, for one number. Every number has its own waiting time, but nights are
/// counted the same way everywhere: a night counts once the band measured resting heart rate and HRV in it.
///
/// The waiting times are WHOOP's:
/// - Recovery 4, Healthspan 21 (fully learned after 90): WHOOP support.
/// - Stress Monitor 4, Health Monitor 7, VO₂ max 14: WHOOP's schedule as listed in EFTM's review of June 2025.
public struct Calibration: Equatable, Sendable {
    public static let recoveryNights = 4
    public static let stressNights = 4
    public static let monitorNights = 7
    public static let vo2MaxNights = 14
    public static let hrvTrendNights = 14
    public static let umbraAgeNights = 21
    public static let umbraAgeFullNights = 90

    public var nightsRecorded: Int
    public var nightsNeeded: Int

    public init(nightsRecorded: Int, nightsNeeded: Int) {
        self.nightsRecorded = nightsRecorded
        self.nightsNeeded = nightsNeeded
    }

    /// 0…1
    public var progress: Double { nightsNeeded == 0 ? 1 : min(1, Double(nightsRecorded) / Double(nightsNeeded)) }
    public var isDone: Bool { nightsRecorded >= nightsNeeded }
    public var nightsLeft: Int { max(0, nightsNeeded - nightsRecorded) }
    /// "4 of 7 nights"
    public var text: String { "\(min(nightsRecorded, nightsNeeded)) of \(nightsNeeded) nights" }
    /// "3 more nights"
    public var leftText: String { "\(nightsLeft) more \(nightsLeft == 1 ? "night" : "nights")" }
}

extension DaySummary {
    /// How far a number that needs `nights` was on this day.
    public func calibration(_ nights: Int) -> Calibration {
        // Demo days, and days made without a count, are complete.
        Calibration(nightsRecorded: isDemo ? nights : (self.nights ?? nights), nightsNeeded: nights)
    }

    /// VO₂ max to show: hidden until there are enough nights. (Calories use the early guess.)
    public var shownVO2Max: Double? { calibration(Calibration.vo2MaxNights).isDone ? vo2Max : nil }
}
