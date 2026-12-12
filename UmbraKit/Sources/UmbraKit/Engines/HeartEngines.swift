import Foundation

/// HRV: how much the gaps between heartbeats vary. Higher usually means more rested.
public enum HeartRateVariability {
    /// Malik filter: drops gaps outside 300–2000 ms and any gap that jumps more
    /// than 20% from the last good one (those are usually missed or extra beats).
    public static func clean(
        _ intervalsMs: [Double],
        minimumMs: Double = 300,
        maximumMs: Double = 2000,
        maximumChange: Double = 0.20
    ) -> [Double] {
        var accepted: [Double] = []
        for interval in intervalsMs where interval >= minimumMs && interval <= maximumMs {
            if let last = accepted.last, abs(interval - last) / last > maximumChange {
                continue
            }
            accepted.append(interval)
        }
        return accepted
    }

    /// RMSSD: root mean square of successive differences, in milliseconds.
    public static func rmssd(_ intervalsMs: [Double]) -> Double? {
        guard intervalsMs.count >= 2 else { return nil }
        var sum = 0.0
        for index in 1..<intervalsMs.count {
            let difference = intervalsMs[index] - intervalsMs[index - 1]
            sum += difference * difference
        }
        return (sum / Double(intervalsMs.count - 1)).squareRoot()
    }
}

public enum RestingHeartRate {
    /// Lowest steady average: the lowest mean of `windowMinutes` minutes in a row.
    /// Pass one heart-rate value per minute.
    public static func fromSleep(minuteHeartRates: [Double], windowMinutes: Int = 5) -> Double? {
        Statistics.lowestRollingMean(minuteHeartRates.filter { $0 > 0 }, window: windowMinutes)
    }
}

public enum MaxHeartRate {
    /// Tanaka formula: 208 − 0.7 × age.
    public static func estimated(age: Int) -> Double {
        208 - 0.7 * Double(age)
    }
}

public enum Sex: String, Codable, Sendable, CaseIterable {
    case male
    case female
}

/// Heart-rate zones as a share of max heart rate.
public enum HeartRateZones {
    /// 0 = below zone 1 (under 50%), then zones 1–5 in 10% steps.
    public static func zone(heartRate: Double, maxHeartRate: Double) -> Int {
        guard maxHeartRate > 0 else { return 0 }
        let share = heartRate / maxHeartRate
        switch share {
        case ..<0.5: return 0
        case ..<0.6: return 1
        case ..<0.7: return 2
        case ..<0.8: return 3
        case ..<0.9: return 4
        default: return 5
        }
    }

    /// Minutes spent in each zone, index 0…5.
    public static func minutesPerZone(heartRates: [Double], sampleMinutes: Double, maxHeartRate: Double) -> [Double] {
        var minutes = [Double](repeating: 0, count: 6)
        for heartRate in heartRates where heartRate > 0 {
            minutes[zone(heartRate: heartRate, maxHeartRate: maxHeartRate)] += sampleMinutes
        }
        return minutes
    }
}

/// Strain 0–21: how hard your heart worked today.
public enum Strain {
    public static let maximum = 21.0
    /// Starting value for the squeeze constant; tune it against your WHOOP trial data.
    public static let defaultScale = 100.0

    /// Banister TRIMP for one stretch of time at one heart rate.
    public static func trimp(heartRate: Double, restingHeartRate: Double, maxHeartRate: Double, minutes: Double, sex: Sex) -> Double {
        let range = maxHeartRate - restingHeartRate
        guard range > 0, minutes > 0 else { return 0 }
        let reserve = Statistics.clamp((heartRate - restingHeartRate) / range, 0, 1)
        let (a, b) = sex == .male ? (0.64, 1.92) : (0.86, 1.67)
        return minutes * reserve * a * exp(b * reserve)
    }

    /// Total load for evenly spaced samples.
    public static func load(heartRates: [Double], sampleMinutes: Double, restingHeartRate: Double, maxHeartRate: Double, sex: Sex) -> Double {
        heartRates.filter { $0 > 0 }.reduce(0) {
            $0 + trimp(heartRate: $1, restingHeartRate: restingHeartRate, maxHeartRate: maxHeartRate, minutes: sampleMinutes, sex: sex)
        }
    }

    /// Squeezes any load onto 0–21. Each extra point gets harder to earn.
    public static func score(load: Double, scale: Double = defaultScale) -> Double {
        guard load > 0, scale > 0 else { return 0 }
        return maximum * (1 - exp(-load / scale))
    }
}

/// Recovery 0–100%: how ready your body is today compared with your normal.
public enum Recovery {
    public struct Inputs: Equatable, Sendable {
        public var hrv: Double
        public var restingHeartRate: Double
        public var sleepPerformance: Double
        public var respiratoryRate: Double

        public init(hrv: Double, restingHeartRate: Double, sleepPerformance: Double, respiratoryRate: Double) {
            self.hrv = hrv
            self.restingHeartRate = restingHeartRate
            self.sleepPerformance = sleepPerformance
            self.respiratoryRate = respiratoryRate
        }
    }

    public struct Baselines: Equatable, Sendable {
        public var hrv: Baseline
        public var restingHeartRate: Baseline
        public var sleepPerformance: Baseline
        public var respiratoryRate: Baseline

        public init(hrv: Baseline, restingHeartRate: Baseline, sleepPerformance: Baseline, respiratoryRate: Baseline) {
            self.hrv = hrv
            self.restingHeartRate = restingHeartRate
            self.sleepPerformance = sleepPerformance
            self.respiratoryRate = respiratoryRate
        }
    }

    /// Starting weights; tune them against your WHOOP trial data.
    public struct Weights: Equatable, Sendable {
        public var hrv = 0.6
        public var restingHeartRate = 0.2
        public var sleep = 0.15
        public var respiratoryRate = 0.05
        public var steepness = 1.2
        public init() {}
    }

    public static func score(_ today: Inputs, baselines: Baselines, weights: Weights = Weights()) -> Double {
        let combined = weights.hrv * baselines.hrv.zScore(today.hrv)
            - weights.restingHeartRate * baselines.restingHeartRate.zScore(today.restingHeartRate)
            + weights.sleep * baselines.sleepPerformance.zScore(today.sleepPerformance)
            - weights.respiratoryRate * baselines.respiratoryRate.zScore(today.respiratoryRate)
        return 100 / (1 + exp(-weights.steepness * combined))
    }

    public static func zone(for score: Double) -> RecoveryZone {
        RecoveryZone(score: score)
    }
}

public enum RecoveryZone: String, Sendable, CaseIterable {
    case red
    case yellow
    case green

    /// Red 0–33, yellow 34–66, green 67–100 (scores are rounded first).
    public init(score: Double) {
        switch score.rounded() {
        case ..<34: self = .red
        case ..<67: self = .yellow
        default: self = .green
        }
    }
}

/// Stress 0–3 compared with your still, daytime minutes from the last 14 days.
public enum StressMonitor {
    public static func score(heartRate: Double, hrv: Double, heartRateBaseline: Baseline, hrvBaseline: Baseline, isMoving: Bool) -> Double? {
        guard !isMoving else { return nil }
        let raw = 1 + 0.5 * heartRateBaseline.zScore(heartRate) - 0.5 * hrvBaseline.zScore(hrv)
        return Statistics.clamp(raw, 0, 3)
    }

    public enum Level: String, Sendable {
        case low, medium, high
    }

    public static func level(for score: Double) -> Level {
        switch score {
        case ..<1: return .low
        case ..<2: return .medium
        default: return .high
        }
    }
}

public enum Calories {
    /// Resting burn per day (Mifflin-St Jeor), in kcal.
    public static func restingPerDay(weightKg: Double, heightCm: Double, age: Int, sex: Sex) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        return sex == .male ? base + 5 : base - 161
    }

    /// Active burn per minute from heart rate (Keytel), in kcal.
    public static func activePerMinute(heartRate: Double, weightKg: Double, age: Int, sex: Sex) -> Double {
        let kilojoules: Double
        switch sex {
        case .male:
            kilojoules = -55.0969 + 0.6309 * heartRate + 0.1988 * weightKg + 0.2017 * Double(age)
        case .female:
            kilojoules = -20.4022 + 0.4472 * heartRate - 0.1263 * weightKg + 0.074 * Double(age)
        }
        return max(0, kilojoules / 4.184)
    }

    /// Total for one-per-minute heart rates. Below `activeThreshold` bpm, uses resting burn.
    public static func total(
        minuteHeartRates: [Double],
        weightKg: Double,
        heightCm: Double,
        age: Int,
        sex: Sex,
        activeThreshold: Double = 90
    ) -> Double {
        let restingPerMinute = restingPerDay(weightKg: weightKg, heightCm: heightCm, age: age, sex: sex) / 1440
        return minuteHeartRates.reduce(0) { sum, heartRate in
            guard heartRate >= activeThreshold else { return sum + restingPerMinute }
            return sum + max(restingPerMinute, activePerMinute(heartRate: heartRate, weightKg: weightKg, age: age, sex: sex))
        }
    }
}

public enum VO2Max {
    /// Uth formula: 15.3 × max HR ÷ resting HR, in ml/kg/min.
    public static func uth(maxHeartRate: Double, restingHeartRate: Double) -> Double? {
        guard restingHeartRate > 0, maxHeartRate > restingHeartRate else { return nil }
        return 15.3 * maxHeartRate / restingHeartRate
    }
}
