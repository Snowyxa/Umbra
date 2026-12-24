import Foundation

/// The details of one night, read from heart rate alone.
///
/// Heart rate drops and steadies when you fall asleep and jumps when you wake up, so a night's
/// minutes can be split into "settling in", asleep and awake. The asleep part is then split into
/// light, deep and REM by `SleepStages` (an estimate from heart rate only, see there).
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
    /// Estimated stages (nil when the night was too short or too patchy to say).
    public var lightMinutes: Int?
    public var deepMinutes: Int?
    public var remMinutes: Int?
    /// The night as stage blocks from bedtime to wake time, for the WHOOP-style sleep graph.
    /// nil for nights saved by older versions or nights too patchy to stage.
    public var hypnogram: [SleepSegment]?
    /// This night's heart-rate levels, for the stages of later nights.
    public var levels: SleepStages.Levels?

    /// Share of time in bed actually asleep, 0–100.
    public var efficiency: Double {
        guard inBedMinutes > 0 else { return 0 }
        return (Double(asleepMinutes) / Double(inBedMinutes) * 100).rounded()
    }

    public init(bedtime: Date, wakeTime: Date, inBedMinutes: Int, asleepMinutes: Int,
                latencyMinutes: Int, awakeMinutes: Int, disturbances: Int,
                lightMinutes: Int? = nil, deepMinutes: Int? = nil, remMinutes: Int? = nil,
                hypnogram: [SleepSegment]? = nil, levels: SleepStages.Levels? = nil) {
        self.bedtime = bedtime
        self.wakeTime = wakeTime
        self.inBedMinutes = inBedMinutes
        self.asleepMinutes = asleepMinutes
        self.latencyMinutes = latencyMinutes
        self.awakeMinutes = awakeMinutes
        self.disturbances = disturbances
        self.lightMinutes = lightMinutes
        self.deepMinutes = deepMinutes
        self.remMinutes = remMinutes
        self.hypnogram = hypnogram
        self.levels = levels
    }
}

/// One block of the sleep graph: a stage, from `startMinute` (minutes after bedtime) for `minutes`.
public struct SleepSegment: Equatable, Sendable, Codable {
    public var stage: SleepStages.Stage
    public var startMinute: Int
    public var minutes: Int

    public init(stage: SleepStages.Stage, startMinute: Int, minutes: Int) {
        self.stage = stage
        self.startMinute = startMinute
        self.minutes = minutes
    }

    /// Joins a minute-by-minute night into blocks. A lone awake minute inside sleep is drawn as
    /// light sleep: wake-ups only count from two minutes (the same rule as the totals).
    public static func blocks(_ timeline: [SleepStages.Stage]) -> [SleepSegment] {
        var minutes = timeline
        for index in minutes.indices.dropFirst().dropLast()
        where minutes[index] == .awake && minutes[index - 1] != .awake && minutes[index + 1] != .awake {
            minutes[index] = .light
        }
        var blocks: [SleepSegment] = []
        for (index, stage) in minutes.enumerated() {
            if let last = blocks.last, last.stage == stage {
                blocks[blocks.count - 1].minutes += 1
            } else {
                blocks.append(SleepSegment(stage: stage, startMinute: index, minutes: 1))
            }
        }
        return blocks
    }
}

public enum SleepAnalysis {
    /// Reads a night from the minutes between `start` and `end`.
    /// With too few recorded minutes it still gives bedtime and duration, counting all of it as sleep.
    /// `earlier`: the levels of your nights before it, to tell the stages apart.
    public static func analyze(minutes: [MinuteHeartRate], start: Date, end: Date, earlier: [SleepStages.Levels] = []) -> SleepDetail {
        let inBed = max(0, Int(end.timeIntervalSince(start) / 60))
        let night = minutes.filter { $0.time >= start && $0.time < end }.sorted { $0.time < $1.time }
        let plain = SleepDetail(bedtime: start, wakeTime: end, inBedMinutes: inBed, asleepMinutes: inBed,
                                latencyMinutes: 0, awakeMinutes: 0, disturbances: 0)
        // Needs most of the night recorded to say anything about wake-ups.
        guard inBed >= 60, Double(night.count) >= Double(inBed) * 0.6,
              let low = Statistics.percentile(night.map(\.bpm), 0.25) else { return plain }

        // Asleep: within a few beats of the night's calm level. Awake: clearly above it.
        let awakeAbove = low + max(10, low * 0.15)
        // Lying perfectly still with a livelier heart is what REM (dreaming) looks like, so with the
        // motion sensor saying "still" the line is higher.
        let stillAwakeAbove = low + max(18, low * 0.35)
        let smooth = rollingMedian(night.map(\.bpm), radius: 1)
        let calm = night.indices.map { smooth[$0] < (night[$0].still == true ? stillAwakeAbove : awakeAbove) }

        // Settling in: until the first 10 calm minutes in a row.
        var latency = 0
        var calmRun = 0
        // Motion, when the band sent it, has the last word: a moving wrist is awake (van Hees 2015).
        let moving = night.map { $0.still == false }
        for index in night.indices {
            calmRun = calm[index] && !moving[index] ? calmRun + 1 : 0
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
        for index in night.indices where night[index].time >= asleepFrom {
            if !calm[index] || moving[index] {
                run += 1
            } else {
                if run >= 2 { awake += run; disturbances += 1 }
                run = 0
            }
        }
        // The last minutes before getting up don't count as a disturbance.
        if run >= 2 { awake += run }

        let asleep = max(0, inBed - latency - awake)

        // Stages, from the recorded minutes that look asleep.
        let asleepMask = night.indices.map { night[$0].time >= asleepFrom && calm[$0] && !moving[$0] }
        var light: Int?, deep: Int?, rem: Int?
        var hypnogram: [SleepSegment]?
        if let stages = SleepStages.classify(heartRates: night.map(\.bpm), asleep: asleepMask, earlier: earlier) {
            // Minute by minute from bedtime: settling in is awake; a minute the band missed takes
            // the stage of the minute before it.
            var timeline = [SleepStages.Stage?](repeating: nil, count: inBed)
            for (index, minute) in night.enumerated() {
                let offset = Int(minute.time.timeIntervalSince(start) / 60)
                if offset >= 0 && offset < inBed { timeline[offset] = stages[index] }
            }
            var previous = SleepStages.Stage.awake
            let filled: [SleepStages.Stage] = timeline.enumerated().map { offset, stage in
                if offset < latency { previous = .awake; return .awake }
                previous = stage ?? previous
                return previous
            }
            hypnogram = SleepSegment.blocks(filled)
            let counted = Double(max(1, stages.filter { $0 != .awake }.count))
            // Scale recorded minutes up to the night's asleep total (a few minutes may be missing).
            func share(_ stage: SleepStages.Stage) -> Int {
                Int((Double(stages.filter { $0 == stage }.count) / counted * Double(asleep)).rounded())
            }
            deep = share(.deep)
            rem = share(.rem)
            light = max(0, asleep - (deep ?? 0) - (rem ?? 0))
        }
        return SleepDetail(bedtime: start, wakeTime: end, inBedMinutes: inBed, asleepMinutes: asleep,
                           latencyMinutes: latency, awakeMinutes: awake, disturbances: disturbances,
                           lightMinutes: light, deepMinutes: deep, remMinutes: rem, hypnogram: hypnogram,
                           levels: SleepStages.levels(heartRates: night.map(\.bpm), asleep: asleepMask))
    }

    static func rollingMedian(_ values: [Double], radius: Int) -> [Double] {
        values.indices.map { index in
            let window = values[max(0, index - radius)...min(values.count - 1, index + radius)].sorted()
            return window[window.count / 2]
        }
    }
}

/// Light, deep and REM sleep, estimated from heart rate alone.
///
/// Big picture: in deep sleep the heart is slow and very steady; in REM it is faster and jumpy
/// (dreaming). Deep sleep comes mostly early in the night, REM mostly late. Studies on wrist
/// wearables (Walch et al. 2019; Altini & Kinnunen 2021) found the useful signals are exactly
/// these: heart rate, its local spread (standard deviation over a few minutes) and a "clock" for
/// how far into the night you are. Adding them took 4-stage accuracy from 57% (motion alone)
/// to 79%. Without motion or a trained model this is a rule-based estimate, not a lab result.
///
/// Every minute is compared with this night and your nights before it (`Levels`), with one fixed bar for deep and one
/// for REM. So a night with less REM shows less REM. Before, deep and REM were a fixed share of each night, and every
/// night came out near 55% light. The two bars were set on simulated nights and four real ones, so that an average
/// night looks normal (about half light). They haven't been checked against a sleep lab or WHOOP.
public enum SleepStages {
    public enum Stage: String, Sendable, Codable { case awake, light, deep, rem }

    /// Minutes either side for the local spread.
    public static let spreadRadius = 5
    /// Minutes either side the stage scores are averaged over. Stages last many minutes, a heartbeat's wobble doesn't.
    /// Without this, real deep and REM periods broke into pieces under 3 minutes, which then counted as light.
    public static let smoothRadius = 5
    /// How clearly a minute has to look like deep or REM sleep (see above).
    static let deepBar = 1.1
    static let remBar = 1.0
    /// Earlier nights to compare with.
    public static let nightsCompared = 14

    /// What your heart did in one night asleep. Kept with the night, so later nights can be compared with it.
    public struct Levels: Equatable, Sendable, Codable {
        /// Heart rate, counted from the night's own middle: a slow night isn't all deep sleep.
        public var heartRate: Baseline
        /// How much it wobbles over a few minutes, as a logarithm (it runs from 0.3 to 8 bpm).
        public var spread: Baseline
    }

    /// No REM in the first hour after falling asleep (the first REM period starts ~70–90 min in).
    public static let noREMMinutes = 60

    /// One stage per minute, or nil with under two hours of sleep.
    public static func classify(heartRates: [Double], asleep: [Bool], earlier: [Levels] = []) -> [Stage]? {
        guard heartRates.count == asleep.count else { return nil }
        let sleeping = asleep.indices.filter { asleep[$0] }
        guard sleeping.count >= 120, let first = sleeping.first, let last = sleeping.last, last > first else { return nil }

        guard let night = features(heartRates, sleeping: sleeping),
              let hrBase = DayBuilder.pooled(([night.levels] + earlier).map(\.heartRate)),
              let spreadBase = DayBuilder.pooled(([night.levels] + earlier).map(\.spread)) else { return nil }

        var deepScore: [Int: Double] = [:]
        var remScore: [Int: Double] = [:]
        for index in sleeping {
            let clock = Double(index - first) / Double(last - first)   // 0 = fell asleep … 1 = woke up
            let hr = hrBase.zScore(heartRates[index] - night.middle)
            let jumpy = spreadBase.zScore(night.spread[index])
            deepScore[index] = -hr - jumpy + (0.5 - clock)
            remScore[index] = jumpy + 0.5 * hr + (clock - 0.5)
        }
        deepScore = smoothed(deepScore, over: sleeping)
        remScore = smoothed(remScore, over: sleeping)
        for index in sleeping where index - first < noREMMinutes { remScore[index, default: 0] -= 3 }

        var stages = [Stage](repeating: .awake, count: heartRates.count)
        for index in sleeping {
            stages[index] = (deepScore[index] ?? 0) >= deepBar ? .deep : (remScore[index] ?? 0) >= remBar ? .rem : .light
        }
        return tidy(stages, asleep: asleep)
    }

    /// This night's own levels, to keep for later nights. nil with under two hours of sleep.
    public static func levels(heartRates: [Double], asleep: [Bool]) -> Levels? {
        let sleeping = asleep.indices.filter { asleep[$0] }
        guard heartRates.count == asleep.count, sleeping.count >= 120 else { return nil }
        return features(heartRates, sleeping: sleeping)?.levels
    }

    private static func features(_ heartRates: [Double], sleeping: [Int]) -> (middle: Double, spread: [Double], levels: Levels)? {
        let spread: [Double] = heartRates.indices.map { index in
            let window = Array(heartRates[max(0, index - spreadRadius)...min(heartRates.count - 1, index + spreadRadius)])
            return log(max(0.2, Statistics.standardDeviation(window) ?? 0))
        }
        guard let middle = Statistics.percentile(sleeping.map { heartRates[$0] }, 0.5),
              let rate = Baseline(values: sleeping.map { heartRates[$0] - middle }),
              let wobble = Baseline(values: sleeping.map { spread[$0] }) else { return nil }
        return (middle, spread, Levels(heartRate: rate, spread: wobble))
    }

    /// Each asleep minute's score, averaged with the asleep minutes around it.
    static func smoothed(_ scores: [Int: Double], over sleeping: [Int]) -> [Int: Double] {
        var result: [Int: Double] = [:]
        for index in sleeping {
            let near = (index - smoothRadius...index + smoothRadius).compactMap { scores[$0] }
            result[index] = near.reduce(0, +) / Double(max(1, near.count))
        }
        return result
    }

    /// Majority vote over 5 minutes, then stage bouts under 3 minutes become light sleep.
    static func tidy(_ stages: [Stage], asleep: [Bool]) -> [Stage] {
        var voted = stages
        for index in stages.indices where asleep[index] {
            let window = stages[max(0, index - 2)...min(stages.count - 1, index + 2)].filter { $0 != .awake }
            let counts = Dictionary(grouping: window, by: { $0 }).mapValues(\.count)
            if let best = counts.max(by: { $0.value < $1.value }),
               best.value > window.count / 2 {
                voted[index] = best.key
            }
        }
        var index = 0
        while index < voted.count {
            var end = index
            while end + 1 < voted.count && voted[end + 1] == voted[index] { end += 1 }
            if voted[index] == .deep || voted[index] == .rem, end - index + 1 < 3 {
                for short in index...end { voted[short] = .light }
            }
            index = end + 1
        }
        return voted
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
