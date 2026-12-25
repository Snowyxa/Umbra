import Foundation

// What Umbra learns about one person. Every number starts at the same value for everybody, moves towards yours
// as days add up, and stays inside safe limits. All of it looks at the last 30 days, so it follows you.

/// How much sleep your body wants on a normal day.
public enum PersonalSleep {
    public static let minimumNights = 14
    /// From this many nights your own number counts fully.
    public static let fullNights = 30
    /// Sleeping short for weeks must not teach Umbra that you need little.
    public static let range = 7.0...9.5
    static let restedNights = 5

    /// Nights that say something: measured, and long enough to be a night.
    static func nights(_ history: [DaySummary]) -> [(hours: Double, hrv: Double, resting: Double)] {
        history.compactMap { day in
            guard !day.isDemo, let hours = day.sleepHours, hours >= 4,
                  let hrv = day.hrv, let resting = day.restingHeartRate else { return nil }
            return (hours, hrv, resting)
        }
    }

    /// The usual length of the nights your heart came out rested: HRV at or above, and resting heart rate at or
    /// below, your middle. nil until there are enough of them.
    static func usualRestedNight(_ nights: [(hours: Double, hrv: Double, resting: Double)]) -> Double? {
        guard nights.count >= minimumNights,
              let hrv = Statistics.percentile(nights.map(\.hrv), 0.5),
              let resting = Statistics.percentile(nights.map(\.resting), 0.5) else { return nil }
        let rested = nights.filter { $0.hrv >= hrv && $0.resting <= resting }.map(\.hours)
        return rested.count >= restedNights ? Statistics.percentile(rested, 0.5) : nil
    }

    /// Your own need in hours, or `standard` while there's nothing to learn from.
    public static func need(_ history: [DaySummary], standard: Double) -> Double {
        let nights = nights(history)
        guard let usual = usualRestedNight(nights) else { return standard }
        let trust = min(1, Double(nights.count) / Double(fullNights))
        let need = Statistics.clamp(standard + (usual - standard) * trust, range.lowerBound, range.upperBound)
        return (need * 4).rounded() / 4
    }
}

/// How much strain you can take and still bounce back.
public enum StrainCapacity {
    public static let minimumDays = 10
    static let fullDays = 20
    /// What a strong day is for most people.
    static let typical = 13.0
    public static let range = -4.0...3.0

    /// Only used to step from one day to the next.
    private static let calendar = Calendar(identifier: .gregorian)

    /// Strain of the days you woke up well from (recovery 50% or more the next morning).
    static func bouncedBack(_ history: [DaySummary]) -> [Double] {
        let days = Dictionary(history.filter { !$0.isDemo }.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        return days.values.compactMap { day in
            guard let strain = day.dayStrain,
                  let next = days[day.day.adding(days: 1, calendar: calendar)]?.recovery, next >= 50 else { return nil }
            return strain
        }
    }

    /// Points to move the strain target up or down. 0 until there are enough days.
    public static func shift(_ history: [DaySummary]) -> Double {
        let strains = bouncedBack(history)
        guard strains.count >= minimumDays, let strong = Statistics.percentile(strains, 0.7) else { return 0 }
        let trust = min(1, Double(strains.count) / Double(fullDays))
        return (Statistics.clamp(strong - typical, range.lowerBound, range.upperBound) * trust).rounded()
    }
}

/// The five things Recovery weighs, each in "your usual wobbles" and turned so that higher is better.
public struct RecoverySignals: Equatable, Sendable, Codable {
    public var hrv: Double
    public var restingHeartRate: Double
    public var sleep: Double
    public var breathing: Double
    public var temperature: Double

    public init(hrv: Double, restingHeartRate: Double, sleep: Double, breathing: Double = 0, temperature: Double = 0) {
        self.hrv = hrv
        self.restingHeartRate = restingHeartRate
        self.sleep = sleep
        self.breathing = breathing
        self.temperature = temperature
    }
}

/// Which signals go with how you say you feel.
public enum RecoveryMix {
    public static let minimumAnswers = 14
    static let fullAnswers = 30

    static let parts: [(signal: KeyPath<RecoverySignals, Double>, weight: WritableKeyPath<Recovery.Weights, Double>, name: String)] = [
        (\.hrv, \.hrv, "HRV"),
        (\.restingHeartRate, \.restingHeartRate, "Resting heart rate"),
        (\.sleep, \.sleep, "Sleep"),
        (\.breathing, \.respiratoryRate, "Breathing"),
        (\.temperature, \.temperature, "Skin temperature")
    ]

    static func answers(_ history: [DaySummary], journal: Journal) -> [(signals: RecoverySignals, feeling: Double)] {
        history.compactMap { day in
            guard !day.isDemo, let signals = day.recoverySignals, let feeling = journal[day.day].feeling else { return nil }
            return (signals, Double(feeling.rawValue))
        }
    }

    /// The standard weights, each moved at most half up or down by how well it matched your feeling.
    /// They always add up to the same, so a score means what it did before.
    public static func weights(_ history: [DaySummary], journal: Journal) -> Recovery.Weights {
        let standard = Recovery.Weights()
        let answers = answers(history, journal: journal)
        guard answers.count >= minimumAnswers else { return standard }
        let trust = min(1, Double(answers.count) / Double(fullAnswers))
        let feelings = answers.map(\.feeling)
        var weights = standard
        for part in parts {
            let match = correlation(answers.map { $0.signals[keyPath: part.signal] }, feelings)
            weights[keyPath: part.weight] *= Statistics.clamp(1 + trust * match, 0.5, 1.5)
        }
        let total = parts.reduce(0) { $0 + standard[keyPath: $1.weight] }
        let now = parts.reduce(0) { $0 + weights[keyPath: $1.weight] }
        for part in parts { weights[keyPath: part.weight] *= total / now }
        return weights
    }

    /// The signal that gained most for you, nil while none did.
    public static func strongest(_ history: [DaySummary], journal: Journal) -> String? {
        let standard = Recovery.Weights()
        let mine = weights(history, journal: journal)
        let gains = parts.map { (name: $0.name, gain: mine[keyPath: $0.weight] / standard[keyPath: $0.weight]) }
        return gains.max { $0.gain < $1.gain }.flatMap { $0.gain > 1.05 ? $0.name : nil }
    }

    /// Pearson's r: 1 = they rise together, -1 = opposite, 0 = nothing to do with each other.
    static func correlation(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, let meanA = Statistics.mean(a), let meanB = Statistics.mean(b) else { return 0 }
        var both = 0.0, squaresA = 0.0, squaresB = 0.0
        for (x, y) in zip(a, b) {
            both += (x - meanA) * (y - meanB)
            squaresA += (x - meanA) * (x - meanA)
            squaresB += (y - meanB) * (y - meanB)
        }
        guard squaresA > 1e-9, squaresB > 1e-9 else { return 0 }
        return both / (squaresA * squaresB).squareRoot()
    }
}
