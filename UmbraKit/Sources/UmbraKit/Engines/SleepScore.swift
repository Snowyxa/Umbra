import Foundation

/// How much sleep you needed, split into its parts, like WHOOP's planner: your usual need, extra for a hard day,
/// and sleep you still owe. WHOOP doesn't publish its numbers, so the sizes here are Umbra's.
public struct SleepNeed: Equatable, Sendable, Codable {
    /// Hours on a normal day.
    public var baseline: Double
    /// Extra hours for the strain of the day before the night.
    public var strain: Double
    /// Extra hours for sleep missed in the nights before.
    public var debt: Double

    public init(baseline: Double, strain: Double = 0, debt: Double = 0) {
        self.baseline = baseline
        self.strain = strain
        self.debt = debt
    }

    public var total: Double { baseline + strain + debt }

    /// Strain up to here is a normal day.
    public static let typicalStrain = 10.0
    /// Nights that can still leave a debt.
    public static let debtNights = 7
    /// The most debt added to one night, in hours. More can't be slept off in one go.
    public static let maximumDebt = 2.0

    /// The need for the night you wake up from on `day`. `history` may be in any order; only earlier days are used.
    public static func forNight(wakingOn day: DayKey, baseline: Double, history: [DaySummary], calendar: Calendar) -> SleepNeed {
        let earlier = Dictionary(history.filter { !$0.isDemo && $0.day < day }.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let strain = earlier[day.adding(days: -1, calendar: calendar)]?.dayStrain ?? 0
        let nights = (1...debtNights).reversed().map { earlier[day.adding(days: -$0, calendar: calendar)]?.sleepHours }
        let mine = PersonalSleep.need(Array(earlier.values), standard: baseline)
        return SleepNeed(baseline: mine,
                         strain: max(0, strain - typicalStrain) * SleepPlanner.minutesPerExtraStrain / 60,
                         debt: debt(slept: nights, baseline: mine))
    }

    /// Hours of debt after these nights (oldest first, nil = not recorded). A short night adds to it, a long night
    /// or a nap pays it off, and half of what's left fades every day.
    /// It's measured against the baseline, so debt never grows from debt.
    static func debt(slept: [Double?], baseline: Double) -> Double {
        let owed = slept.reduce(0.0) { owed, hours in
            guard let hours else { return owed / 2 }
            return max(0, owed + baseline - hours) / 2
        }
        return min(maximumDebt, owed)
    }
}

extension DayKey {
    /// Minutes on the clock from this day's midnight (below zero for the evening before). Counting real minutes would
    /// make the same bedtime look an hour off in the night summer time starts or ends.
    func clockMinutes(to time: Date, calendar: Calendar) -> Double {
        let midnight = startDate(in: calendar), zone = calendar.timeZone
        let shift = zone.secondsFromGMT(for: time) - zone.secondsFromGMT(for: midnight)
        return (time.timeIntervalSince(midnight) + Double(shift)) / 60
    }
}

/// How alike your sleep times are over four nights, 0–100.
///
/// WHOOP asks how often you're in the same state (asleep or awake) at the same clock time on four days in a row.
/// Umbra compares every two nights: the time both were asleep, as a share of the time at least one was. The average is the score.
/// The same times give 100. Going to bed and getting up an hour later, on an 8-hour night, gives 78.
public enum SleepConsistency {
    public static let nights = 4
    public static let minimumNights = 3

    public static func score(_ days: [DaySummary], calendar: Calendar) -> Double? {
        // Minutes from the midnight of the wake-up day, not a time of day: waking at 11:50 and 12:10 is
        // 20 minutes apart, wherever the clock turns over.
        let spans = days.sorted { $0.day > $1.day }.prefix(nights).compactMap { day -> (from: Double, to: Double)? in
            guard let sleep = day.sleep else { return nil }
            let from = day.day.clockMinutes(to: sleep.bedtime, calendar: calendar)
            let to = day.day.clockMinutes(to: sleep.wakeTime, calendar: calendar)
            guard to > from else { return nil }
            return (from, to)
        }
        guard spans.count >= minimumNights else { return nil }
        var shares: [Double] = []
        for first in spans.indices {
            for second in spans.indices where second > first {
                let a = spans[first], b = spans[second]
                let both = max(0, min(a.to, b.to) - max(a.from, b.from))
                shares.append(both / ((a.to - a.from) + (b.to - b.from) - both))
            }
        }
        return Statistics.mean(shares).map { ($0 * 100).rounded() }
    }
}

/// Sleep performance, 0–100.
///
/// WHOOP builds it from hours against need, consistency, efficiency and sleep stress, and keeps the weights secret.
/// Here the hours carry the score, and a restless or irregular night takes off up to 10% each.
/// Sleep stress isn't in it yet: it needs more nights to know what's high for you.
public enum SleepScore {
    public static let maximumPenalty = 0.1
    /// Nothing is taken off from here up, and the most from the low end down.
    static let efficiencyRange = 70.0...90.0
    static let consistencyRange = 40.0...80.0

    public static func performance(sleptHours: Double, needHours: Double, efficiency: Double?, consistency: Double?) -> Double {
        let hours = SleepPlanner.performance(sleptHours: sleptHours, needHours: needHours)
        return (hours * (1 - penalty(efficiency, efficiencyRange)) * (1 - penalty(consistency, consistencyRange))).rounded()
    }

    static func penalty(_ value: Double?, _ range: ClosedRange<Double>) -> Double {
        guard let value else { return 0 }
        let short = (range.upperBound - value) / (range.upperBound - range.lowerBound)
        return Statistics.clamp(short, 0, 1) * maximumPenalty
    }
}
