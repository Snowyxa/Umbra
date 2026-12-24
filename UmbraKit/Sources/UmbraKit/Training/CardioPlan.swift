import Foundation

/// How to raise your VO₂ max: where you are, one proven session with your own heart rates, and whether today suits it.
///
/// The session is 4 × 4 minutes at 90–95% of max heart rate with 3 easy minutes in between:
/// - Helgerud et al. 2007: it raised VO₂ max more than the same amount of calm or steady training.
/// - Hov et al. 2023: 48 well-trained men of 23 ± 3 years, 3 times a week for 8 weeks: +6.5%, against +3.3% or
///   nothing for sprints.
public struct CardioPlan: Equatable, Sendable {
    public struct Step: Equatable, Sendable, Identifiable {
        public var id: String { title }
        public var title: String
        public var detail: String
        /// Heart rate to aim for, in bpm.
        public var heartRate: ClosedRange<Int>
    }

    /// Middle of the last 7 days (one odd day doesn't move it). nil until there are enough nights.
    public var value: Int?
    public var calibration: Calibration
    /// The middle value for your age and sex (FRIEND registry, measured in a lab).
    public var average: Int
    public var steps: [Step]
    /// Minutes this week at 90% of your max or more: the ones that count most.
    public var hardMinutes: Int
    /// Minutes this week in zones 2 and 3.
    public var easyMinutes: Int
    public var isGoodDay: Bool
    public var today: String

    public static let rounds = 4
    /// Warm-up, 4 hard parts, 3 breaks in between, cool-down.
    public static let sessionMinutes = 10 + rounds * 4 + (rounds - 1) * 3 + 5
    /// This many hard minutes the day before was a hard session.
    static let hardDayMinutes = 8

    /// - Parameters:
    ///   - recentValues: VO₂ max of the last 7 days, any order.
    ///   - weekZones: zone minutes (zones 1–5) of each day this week, up to today.
    ///   - todayZones, yesterdayZones: to keep two hard days apart.
    ///   - sportTomorrow: the name of the sport planned for tomorrow, if any.
    public static func make(recentValues: [Double], age: Int, sex: Sex, maxHeartRate: Double, weekZones: [[Int]],
                            todayZones: [Int]?, yesterdayZones: [Int]?, recovery: Double?, sportTomorrow: String?,
                            calibration: Calibration = Calibration(nightsRecorded: 14, nightsNeeded: 14)) -> CardioPlan {
        func bpm(_ share: Double) -> Int { Int((share * maxHeartRate).rounded()) }
        func minutes(_ zones: [Int]?, _ wanted: ClosedRange<Int>) -> Int {
            guard let zones, zones.count == 5 else { return 0 }
            return wanted.reduce(0) { $0 + zones[$1 - 1] }
        }
        let steps = [
            Step(title: "Warm up", detail: "10 min, easy", heartRate: bpm(0.6)...bpm(0.7)),
            Step(title: "Hard", detail: "4 min. You can only say a few words", heartRate: bpm(0.9)...bpm(0.95)),
            Step(title: "Easy", detail: "3 min. Keep moving, then go again: 4 hard parts in all", heartRate: bpm(0.6)...bpm(0.7)),
            Step(title: "Cool down", detail: "5 min, easy", heartRate: bpm(0.5)...bpm(0.6)),
        ]

        var isGoodDay = false
        let today: String
        if minutes(todayZones, 5...5) >= hardDayMinutes {
            today = "You already went hard today. Leave a day in between."
        } else if minutes(yesterdayZones, 5...5) >= hardDayMinutes {
            today = "Yesterday was hard. Keep today easy and do this tomorrow."
        } else if let recovery, recovery < 34 {
            today = "Recovery is low (\(Int(recovery))%). Pick another day."
        } else if let sportTomorrow {
            today = "\(sportTomorrow) is planned tomorrow. Better do this on a day with an easy day after it."
        } else {
            isGoodDay = true
            today = recovery.map { "Recovery is \(Int($0))%. A good day for this." } ?? "No recovery score yet. Fine if you feel fresh."
        }

        return CardioPlan(value: calibration.isDone ? Statistics.percentile(recentValues, 0.5).map { Int($0.rounded()) } : nil,
                          calibration: calibration,
                          average: Int(UmbraAge.referenceVO2Max(age: Double(age), sex: sex).rounded()),
                          steps: steps,
                          hardMinutes: weekZones.reduce(0) { $0 + minutes($1, 5...5) },
                          easyMinutes: weekZones.reduce(0) { $0 + minutes($1, 2...3) },
                          isGoodDay: isGoodDay, today: today)
    }

    /// Cooper's 12-minute run: metres covered → VO₂ max.
    public static func cooper(metres: Double) -> Int { max(0, Int(((metres - 504.9) / 44.73).rounded())) }
}
