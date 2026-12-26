import Foundation

/// Made-up but realistic days, so the dashboard has something to show before
/// the band has recorded anything. Every demo day is marked `isDemo = true`.
/// The same day always gives the same numbers.
public enum DemoData {
    public static func summary(for day: DayKey, calendar: Calendar) -> DaySummary {
        var random = SeededRandom(seed: UInt64(day.year * 10_000 + day.month * 100 + day.day))

        let recovery = random.double(in: 25...95)
        let need = random.double(in: 7.5...9)
        let performance = random.double(in: 62...100)
        let start = day.startDate(in: calendar)
        let weekday = calendar.component(.weekday, from: start)

        var activities: [ActivitySummary] = []
        if [1, 6, 7].contains(weekday) {
            let tennisStrain = random.double(in: 11...15)
            activities.append(activity(.tennis, day: day, startHour: 10, minutes: 90, strain: tennisStrain, random: &random, calendar: calendar))
        }
        if [2, 4].contains(weekday) {
            let liftStrain = random.double(in: 7...10)
            activities.append(activity(.weightlifting, day: day, startHour: 18, minutes: 60, strain: liftStrain, random: &random, calendar: calendar))
        }
        let baseStrain = random.double(in: 4...8)
        let strain = min(Strain.maximum, baseStrain + activities.reduce(0) { $0 + $1.strain * 0.6 })

        var stress: [StressPoint] = []
        var level = random.double(in: 0.6...1.4)
        for minute in stride(from: 7 * 60, through: 23 * 60, by: 15) {
            level = Statistics.clamp(level + random.double(in: -0.35...0.35), 0, 3)
            stress.append(StressPoint(minuteOfDay: minute, value: (level * 100).rounded() / 100))
        }

        // Last night: bedtime around 23:00, a few short wake-ups.
        let sleepMinutes = Int(need * performance / 100 * 60)
        let latency = Int(random.double(in: 6...22))
        let awake = Int(random.double(in: 10...40))
        let bedtime = start.addingTimeInterval(-Double(Int(random.double(in: 30...95))) * 60)
        let inBed = sleepMinutes + latency + awake
        let sleepDetail = SleepDetail(
            bedtime: bedtime, wakeTime: bedtime.addingTimeInterval(Double(inBed) * 60),
            inBedMinutes: inBed, asleepMinutes: sleepMinutes, latencyMinutes: latency,
            awakeMinutes: awake, disturbances: Int(random.double(in: 2...8))
        )
        let demoNight = demoStages(inBed: inBed, latency: latency, awake: awake)
        var sleepWithStages = sleepDetail
        sleepWithStages.deepMinutes = demoNight.filter { $0 == .deep }.count
        sleepWithStages.remMinutes = demoNight.filter { $0 == .rem }.count
        sleepWithStages.lightMinutes = max(0, sleepMinutes - (sleepWithStages.deepMinutes ?? 0) - (sleepWithStages.remMinutes ?? 0))
        sleepWithStages.hypnogram = SleepSegment.blocks(demoNight)
        let active = activities.reduce(0) { $0 + $1.durationMinutes }
        let zones = [Int(random.double(in: 60...140)), Int(random.double(in: 20...60)) + active / 3,
                     active / 3, active / 5, active / 12]

        let wakeMinute = min(7 * 60, max(0, Int(sleepDetail.wakeTime.timeIntervalSince(start) / 60)))
        let sleepStress = stride(from: 0, to: wakeMinute, by: 15).map { minute in
            StressPoint(minuteOfDay: minute, value: ((0.45 + 0.25 * sin(Double(minute) / 45)) * 100).rounded() / 100)
        }

        return DaySummary(
            day: day,
            recovery: recovery.rounded(),
            dayStrain: (strain * 10).rounded() / 10,
            sleepPerformance: performance.rounded(),
            sleepHours: need * performance / 100,
            sleepNeedHours: need,
            hrv: random.double(in: 45...95).rounded(),
            restingHeartRate: random.double(in: 48...60).rounded(),
            respiratoryRate: (random.double(in: 13.5...16) * 10).rounded() / 10,
            steps: Int(random.double(in: 4000...14000)),
            calories: random.double(in: 2000...3200).rounded(),
            restingCalories: 1750,
            vo2Max: random.double(in: 50...56).rounded(),
            bloodOxygen: (random.double(in: 95.5...98.5) * 10).rounded() / 10,
            skinTemperature: (random.double(in: 33.7...34.2) * 100).rounded() / 100,
            stress: stress,
            activities: activities,
            sleep: sleepWithStages,
            zoneMinutes: zones,
            isDemo: true,
            sleepStress: sleepStress
        )
    }

    private static func activity(
        _ kind: ActivitySummary.Kind,
        day: DayKey,
        startHour: Int,
        minutes: Int,
        strain: Double,
        random: inout SeededRandom,
        calendar: Calendar
    ) -> ActivitySummary {
        let start = day.startDate(in: calendar).addingTimeInterval(Double(startHour) * 3600)
        let average = Int(random.double(in: 125...150))
        return ActivitySummary(
            id: "\(day)-\(kind.rawValue)",
            kind: kind,
            start: start,
            end: start.addingTimeInterval(Double(minutes) * 60),
            strain: (strain * 10).rounded() / 10,
            averageHeartRate: average,
            maxHeartRate: average + Int(random.double(in: 25...40)),
            calories: random.double(in: 450...850).rounded(),
            wasAutoDetected: kind == .tennis
        )
    }

    /// A believable night for the demo, minute by minute: settling in, then ~90-minute cycles with
    /// more deep sleep early and more REM late, and the night's wake-ups spread over the later cycles.
    static func demoStages(inBed: Int, latency: Int, awake: Int) -> [SleepStages.Stage] {
        var night = [SleepStages.Stage](repeating: .awake, count: min(latency, inBed))
        var awakeLeft = awake
        var cycle = 0
        while night.count < inBed {
            let deep = max(5, 40 - 12 * cycle), rem = min(40, 10 + 9 * cycle)
            var parts: [(SleepStages.Stage, Int)] = [(.light, 20), (.deep, deep), (.light, max(5, 90 - 20 - deep - rem)), (.rem, rem)]
            if cycle > 0, awakeLeft > 0 {
                let wake = min(awakeLeft, max(2, awake / 3))
                parts.insert((.awake, wake), at: 0)
                awakeLeft -= wake
            }
            for (stage, minutes) in parts { night += Array(repeating: stage, count: minutes) }
            cycle += 1
        }
        return Array(night.prefix(inBed))
    }
}

/// SplitMix64: a tiny random number generator that repeats for the same seed.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// A value in the range, using 53 random bits.
    public mutating func double(in range: ClosedRange<Double>) -> Double {
        let unit = Double(next() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
