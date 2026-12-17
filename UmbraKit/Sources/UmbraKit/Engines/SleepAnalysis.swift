import Foundation

/// The details of one night, read from heart rate alone.
///
/// Heart rate drops and steadies when you fall asleep and jumps when you wake up, so a night's
/// minutes can be split into "settling in", asleep and awake. This can't tell REM from deep sleep;
/// those need the band's motion and temperature sensors.
public struct SleepDetail: Equatable, Sendable, Codable {
    public var bedtime: Date
    public var wakeTime: Date
    /// Bedtime to wake time.
    public var inBedMinutes: Int
    public var asleepMinutes: Int
    /// From lying down until heart rate settled.
    public var latencyMinutes: Int
    /// Minutes awake after falling asleep.
    public var awakeMinutes: Int
    /// Times you woke up for two minutes or more.
    public var disturbances: Int

    /// Share of time in bed actually asleep, 0–100.
    public var efficiency: Double {
        guard inBedMinutes > 0 else { return 0 }
        return (Double(asleepMinutes) / Double(inBedMinutes) * 100).rounded()
    }

    public init(bedtime: Date, wakeTime: Date, inBedMinutes: Int, asleepMinutes: Int,
                latencyMinutes: Int, awakeMinutes: Int, disturbances: Int) {
        self.bedtime = bedtime
        self.wakeTime = wakeTime
        self.inBedMinutes = inBedMinutes
        self.asleepMinutes = asleepMinutes
        self.latencyMinutes = latencyMinutes
        self.awakeMinutes = awakeMinutes
        self.disturbances = disturbances
    }
}

public enum SleepAnalysis {
    /// Reads a night from the minutes between `start` and `end`.
    /// With too few recorded minutes it still gives bedtime and duration, counting all of it as sleep.
    public static func analyze(minutes: [MinuteHeartRate], start: Date, end: Date) -> SleepDetail {
        let inBed = max(0, Int(end.timeIntervalSince(start) / 60))
        let night = minutes.filter { $0.time >= start && $0.time < end }.sorted { $0.time < $1.time }
        let plain = SleepDetail(bedtime: start, wakeTime: end, inBedMinutes: inBed, asleepMinutes: inBed,
                                latencyMinutes: 0, awakeMinutes: 0, disturbances: 0)
        // Needs most of the night recorded to say anything about wake-ups.
        guard inBed >= 60, Double(night.count) >= Double(inBed) * 0.6,
              let low = Statistics.percentile(night.map(\.bpm), 0.25) else { return plain }

        // Asleep: within a few beats of the night's calm level. Awake: clearly above it.
        let awakeAbove = low + max(10, low * 0.15)
        let smooth = rollingMedian(night.map(\.bpm), radius: 1)

        // Settling in: until the first 10 calm minutes in a row.
        var latency = 0
        var calmRun = 0
        for (index, bpm) in smooth.enumerated() {
            calmRun = bpm < awakeAbove ? calmRun + 1 : 0
            if calmRun >= 10 {
                latency = max(0, Int(night[index - 9].time.timeIntervalSince(start) / 60))
                break
            }
        }
        latency = min(latency, 90)

        // Wake-ups after that: runs of two or more minutes above the line.
        var awake = 0
        var disturbances = 0
        var run = 0
        let asleepFrom = start.addingTimeInterval(Double(latency) * 60)
        for (index, bpm) in smooth.enumerated() where night[index].time >= asleepFrom {
            if bpm >= awakeAbove {
                run += 1
            } else {
                if run >= 2 { awake += run; disturbances += 1 }
                run = 0
            }
        }
        // The last minutes before getting up don't count as a disturbance.
        if run >= 2 { awake += run }

        let asleep = max(0, inBed - latency - awake)
        return SleepDetail(bedtime: start, wakeTime: end, inBedMinutes: inBed, asleepMinutes: asleep,
                           latencyMinutes: latency, awakeMinutes: awake, disturbances: disturbances)
    }

    static func rollingMedian(_ values: [Double], radius: Int) -> [Double] {
        values.indices.map { index in
            let window = values[max(0, index - radius)...min(values.count - 1, index + radius)].sorted()
            return window[window.count / 2]
        }
    }
}

/// Time in each heart-rate zone, by share of your max heart rate.
public enum HeartZones {
    /// Lower edges of zones 1–5 as a share of max heart rate.
    public static let edges: [Double] = [0.5, 0.6, 0.7, 0.8, 0.9]
    public static let names = ["Very light", "Light", "Moderate", "Hard", "Maximum"]

    /// Minutes in zones 1–5. Minutes below zone 1 aren't counted.
    public static func minutes(heartRates: [Double], maxHeartRate: Double) -> [Int] {
        var zones = [0, 0, 0, 0, 0]
        guard maxHeartRate > 0 else { return zones }
        for bpm in heartRates {
            let share = bpm / maxHeartRate
            guard let zone = edges.lastIndex(where: { share >= $0 }) else { continue }
            zones[zone] += 1
        }
        return zones
    }
}
