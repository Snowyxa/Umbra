import Foundation

/// The menstrual cycle, from the first days you tap. An extra: off until you switch it on.
///
/// The phases are the textbook ones: about 14 days between ovulation and the next period, whatever the length of the cycle.
/// An estimate from dates: not for birth control and not medical advice.
public struct CycleLog: Codable, Equatable, Sendable {
    public enum Phase: String, Sendable {
        case period, follicular, ovulation, luteal

        public var title: String { rawValue.capitalized }

        public var advice: String {
            switch self {
            case .period: return "Energy can be lower. Train by how you feel."
            case .follicular: return "Many people recover well now. A good time for hard training."
            case .ovulation: return "Around ovulation. HRV often starts to drop after this."
            case .luteal: return "A warmer skin, higher resting heart rate and lower HRV are normal now."
            }
        }
    }

    public struct Status: Equatable, Sendable {
        /// 1 = the first day of your period.
        public var day: Int
        public var phase: Phase
        public var length: Int
        /// Only after two whole cycles: before that it would be a textbook's, not yours.
        public var next: DayKey?
    }

    /// The first day of every period, oldest first.
    public private(set) var starts: [DayKey] = []

    /// Cycles outside this are a forgotten tap, not a cycle.
    static let plausible = 18...50
    static let usualLength = 28

    public init() {}

    /// On, or off again when it was a mistake. A day close to one you tapped moves it.
    public mutating func toggle(_ day: DayKey, calendar: Calendar) {
        if starts.contains(day) { starts.removeAll { $0 == day }; return }
        starts.removeAll { abs(Self.days(from: $0, to: day, calendar)) < 10 }
        starts = (starts + [day]).sorted()
    }

    static func days(from first: DayKey, to last: DayKey, _ calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: first.startDate(in: calendar), to: last.startDate(in: calendar)).day ?? 0
    }

    /// The lengths of your last six whole cycles.
    func lengths(_ calendar: Calendar) -> [Int] {
        Array(zip(starts, starts.dropFirst()).map { Self.days(from: $0, to: $1, calendar) }.filter(Self.plausible.contains).suffix(6))
    }

    /// nil before the first tap, and when the last one is too long ago to say anything.
    public func status(on day: DayKey, calendar: Calendar) -> Status? {
        guard let start = starts.last(where: { $0 <= day }) else { return nil }
        let number = Self.days(from: start, to: day, calendar) + 1
        guard number <= Self.plausible.upperBound else { return nil }
        let known = lengths(calendar)
        // The middle one: a single odd cycle doesn't move it.
        let length = known.isEmpty ? Self.usualLength : known.sorted()[known.count / 2]
        let ovulation = length - 14
        let phase: Phase = number <= 5 ? .period : number < ovulation - 1 ? .follicular : number <= ovulation + 1 ? .ovulation : .luteal
        return Status(day: number, phase: phase, length: length,
                      next: known.count >= 2 ? start.adding(days: length, calendar: calendar) : nil)
    }

    /// How much warmer your skin is in the second half of your cycle, from your own nights. nil below eight nights on either side.
    public func warmerAfterOvulation(_ history: [DaySummary], calendar: Calendar) -> Double? {
        var before: [Double] = [], after: [Double] = []
        for day in history where !day.isDemo {
            guard let warmth = day.skinTemperature, let status = status(on: day.day, calendar: calendar) else { continue }
            switch status.phase {
            case .follicular: before.append(warmth)
            case .luteal: after.append(warmth)
            default: break
            }
        }
        guard before.count >= 8, after.count >= 8, let low = Statistics.mean(before), let high = Statistics.mean(after) else { return nil }
        return high - low
    }
}
