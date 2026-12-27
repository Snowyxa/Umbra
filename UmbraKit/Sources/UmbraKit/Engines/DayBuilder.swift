import Foundation

/// Builds a day's numbers from recorded heart rate and that day's activities.
///
/// Strain, zones and activities follow the day's `DayWindow` (from night to night). Resting calories, steps and
/// the stress chart follow the clock.
///
/// Sleep counts for the morning you wake up. Recovery needs a few earlier days to compare with,
/// so the first night has none and the next few are marked as an early estimate. Numbers the band can't give on its own
/// (blood oxygen, skin temperature) stay empty.
///
/// Today always has calories (resting burn so far, plus activities and steps), even when the
/// band wasn't connected. With no sleep recorded, resting heart rate and HRV come from your
/// calmest awake minutes instead (kept apart, so recovery only compares nights with nights).
public enum DayBuilder {
    public struct Inputs: Sendable {
        public var day: DayKey
        /// Minutes from the evening before the day until the end of it (or now), oldest first.
        public var minutes: [MinuteHeartRate]
        /// Raw samples for the same span, for beat-to-beat gaps (HRV), oldest first.
        public var samples: [HeartReading]
        /// Detected activities + your edits. May include the days around it; only this day's are kept.
        public var activities: [ActivitySummary]
        public var profile: UserProfile
        public var baselineSleepHours: Double
        /// Earlier days, in any order. Demo days are left out.
        public var history: [DaySummary]
        public var now: Date
        /// Steps from the iPhone, plus the ones only the band saw (`BandSteps`), when known.
        public var steps: Int?
        /// The band's motion and skin temperature for the same span (from its stored history), oldest first.
        public var body: [BodySample] = []
        /// Blood oxygen in the band's stored history, oldest first.
        public var extras: [BandExtra] = []
        /// What counts for this day. nil = midnight to midnight.
        public var window: DayWindow?
        /// Your morning check-ins: recovery learns from the earlier ones.
        public var journal = Journal()

        public init(day: DayKey, minutes: [MinuteHeartRate], samples: [HeartReading], activities: [ActivitySummary],
                    profile: UserProfile, baselineSleepHours: Double, history: [DaySummary], now: Date, steps: Int? = nil) {
            self.steps = steps
            self.day = day
            self.minutes = minutes
            self.samples = samples
            self.activities = activities
            self.profile = profile
            self.baselineSleepHours = baselineSleepHours
            self.history = history
            self.now = now
        }
    }

    /// Stress compares with this many earlier days, like WHOOP.
    public static let stressBaselineDays = 14
    /// Minutes of data needed before strain or calories are shown.
    public static let minimumMinutes = 30
    /// Share of heart-rate reserve below which a minute adds no day strain.
    public static let strainFloorShare = 0.3

    public static func build(_ input: Inputs, calendar: Calendar) -> DaySummary? {
        let dayStart = input.day.startDate(in: calendar)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
        let window = input.window ?? .clock(input.day, calendar: calendar)
        var activities = input.activities.filter { window.contains($0, calendar: calendar) }.sorted { $0.start < $1.start }
        let dayMinutes = input.minutes.filter { window.contains($0.time) }
        let isToday = window.contains(input.now)
        guard !dayMinutes.isEmpty || !activities.isEmpty || (input.steps ?? 0) > 0 || isToday else { return nil }

        // Newest first, once for everything below.
        let history = input.history.filter { !$0.isDemo && $0.day < input.day }.sorted { $0.day > $1.day }
        let age = input.profile.age(on: input.now, calendar: calendar)
        let profileMax = input.profile.maxHeartRate(on: input.now, calendar: calendar)
        let dailyPeaks = history.compactMap { day in
            day.activities.filter { !$0.kind.isRest }.map { Double($0.maxHeartRate) }.max()
        }
        let maxHR = MaxHeartRate.learned(dailyPeaks: dailyPeaks, floor: profileMax) ?? profileMax

        // Sleep: the longest sleep that ends this morning, plus naps.
        let sleeps = activities.filter { $0.kind == .sleep }
        let mainSleep = sleeps.max { $0.durationMinutes < $1.durationMinutes }
        let restMinutes = activities.filter(\.kind.isRest).reduce(0) { $0 + $1.durationMinutes }
        var restingHR: Double?
        var hrv: Double?
        var breathing: Double?
        var sleepDetail: SleepDetail?
        var skinTemperature: Double?
        var bloodOxygen: Double?
        if let sleep = mainSleep {
            let nightBody = Array(input.body.between(sleep.start, sleep.end, { $0.time }))
            let earlierLevels = history.compactMap { $0.sleep?.levels }.prefix(SleepStages.nightsCompared)
            sleepDetail = SleepAnalysis.analyze(minutes: MinuteHeartRate.withMotion(input.minutes, body: nightBody),
                                                start: sleep.start, end: sleep.end, earlier: Array(earlierLevels))
            skinTemperature = MotionSleep.skinTemperature(nightBody, from: sleep.start, to: sleep.end)
            bloodOxygen = BloodOxygen.night(input.extras, from: sleep.start, to: sleep.end)
            let sleepMinutes = input.minutes.filter { $0.time >= sleep.start && $0.time < sleep.end }.map(\.bpm)
            restingHR = RestingHeartRate.fromSleep(minuteHeartRates: sleepMinutes).map { ($0 * 10).rounded() / 10 }
            let nightSamples = Array(input.samples.between(sleep.start, sleep.end, { $0.time }))
            let gaps = nightSamples.flatMap(\.rrMs).map(Double.init)
            hrv = HeartRateVariability.night(nightSamples).map { $0.rounded() }
            breathing = Breathing.rate(intervalsMs: gaps).flatMap { (6...30).contains($0) ? $0 : nil }
        }

        // Hours asleep: time awake in bed doesn't count.
        let awakeInBed = sleepDetail.map { max(0, $0.inBedMinutes - $0.asleepMinutes) } ?? 0
        let sleepHours: Double? = restMinutes > 0 ? Double(max(0, restMinutes - awakeInBed)) / 60 : nil

        // No night recorded: estimates from the calmest awake minutes.
        let awakeResting: Double? = restingHR == nil && dayMinutes.count >= 60
            ? Statistics.percentile(dayMinutes.map(\.bpm), 0.05).map { $0.rounded() } : nil
        let awakeHRV: Double? = hrv == nil
            ? HeartRateVariability.calmest(Array(input.samples.between(window.start, window.end, { $0.time }))).map { $0.rounded() } : nil
        let fallbackResting = restingHR
            ?? history.compactMap(\.restingHeartRate).first
            ?? Statistics.percentile(dayMinutes.map(\.bpm), 0.1)
            ?? 60

        // Fitness estimate, from calm-awake heart rate (see VO2Max).
        let rests = activities.filter(\.kind.isRest)
        let awakeMinutes = dayMinutes.filter { minute in !rests.contains { minute.time >= $0.start && minute.time < $0.end } }.map(\.bpm)
        func fitness(_ resting: Double?) -> Double? {
            resting.flatMap { VO2Max.uth(maxHeartRate: maxHR, restingHeartRate: $0) }
        }
        // Early in the day there's too little awake time to measure it: fitness doesn't change overnight, so the
        // last known number stays. Only without one is it guessed from the night.
        let known = history.compactMap(\.vo2Max)
        let measured = awakeMinutes.count >= VO2Max.minimumAwakeMinutes ? fitness(Statistics.percentile(awakeMinutes, 0.05)) : nil
        let fitnessNow = measured.map { VO2Max.steady(measured: $0, earlier: known) }
            ?? known.first ?? fitness(restingHR.map { $0 * VO2Max.awakeOverAsleep } ?? awakeResting)
        // One decimal: in whole numbers the small steps would round away.
        let vo2Max = fitnessNow.map { ($0 * 10).rounded() / 10 }

        // Calories: resting burn for the day so far, plus heart rate, activities and steps.
        let elapsed = min(1440, max(0, min(input.now, dayEnd).timeIntervalSince(dayStart) / 60))
        let rates = Energy.Rates(profile: input.profile, age: age, vo2Max: vo2Max,
                                 restingHeartRate: restingHR ?? awakeResting ?? history.compactMap(\.restingHeartRate).first,
                                 maxHeartRate: maxHR)
        var activityParts: [(kind: ActivitySummary.Kind, minutes: Double, minutesWithHeartRate: Double)] = []
        var liftingExcess = 0.0
        for index in activities.indices where !activities[index].kind.isRest {
            let activity = activities[index]
            let heartRates = dayMinutes.filter { $0.time >= activity.start && $0.time < activity.end }.map(\.bpm)
            let minutes = Double(activity.durationMinutes)
            activityParts.append((kind: activity.kind, minutes: minutes, minutesWithHeartRate: Double(heartRates.count)))
            // Priced here and not where it's detected or logged: only the whole day knows your resting heart rate and fitness.
            let burned = rates.active(kind: activity.kind, minuteHeartRates: heartRates)
            liftingExcess += rates.active(minuteHeartRates: heartRates) - burned
            activities[index].calories = (burned
                + rates.active(kind: activity.kind, minutesWithoutHeartRate: minutes - Double(heartRates.count))).rounded()
        }
        let burn: Energy.Burn? = elapsed > 0
            ? Energy.day(.init(elapsedMinutes: elapsed, minuteHeartRates: dayMinutes.map(\.bpm), activities: activityParts, steps: input.steps,
                               liftingExcess: liftingExcess),
                         rates: rates)
            : nil

        // Strain from every recorded minute of the day.
        var dayStrain: Double?
        if dayMinutes.count >= minimumMinutes {
            // Only effort counts: minutes below 30% of your heart-rate reserve (sitting, walking around the house)
            // would otherwise add up to a big number on a quiet day.
            let effortFloor = fallbackResting + strainFloorShare * (maxHR - fallbackResting)
            let load = Strain.load(heartRates: dayMinutes.map(\.bpm).filter { $0 >= effortFloor }, sampleMinutes: 1,
                                   restingHeartRate: fallbackResting, maxHeartRate: maxHR, sex: input.profile.sex)
            dayStrain = (Strain.score(load: load) * 10).rounded() / 10
        }

        // Sleep need: your baseline, plus a little for yesterday's strain and for sleep you still owe.
        let need = SleepNeed.forNight(wakingOn: input.day, baseline: input.baselineSleepHours, history: history, calendar: calendar)
        let consistency = sleepDetail.flatMap { night in
            SleepConsistency.score([DaySummary(day: input.day, sleep: night)] + history, calendar: calendar)
        }
        let performance = sleepHours.map {
            SleepScore.performance(sleptHours: $0, needHours: need.total, efficiency: sleepDetail?.efficiency, consistency: consistency)
        }

        let earlierNights = history.filter { $0.hrv != nil && $0.restingHeartRate != nil }
        let signals = recoverySignals(hrv: hrv, restingHR: restingHR, sleepPerformance: performance,
                                      breathing: breathing, temperature: skinTemperature, earlier: earlierNights)
        let weights = RecoveryMix.weights(Array(history.prefix(HRVReadiness.baselineNights)), journal: input.journal)
        let recovery = signals.map { Recovery.score($0, weights: weights).rounded() }

        // Drawn on a clock from 00:00 to 24:00, so by the clock.
        // Walking around raises your heart rate too, and that isn't stress.
        let moving = movingMinutes(input.body.between(dayStart, dayEnd, { $0.time }))
        let quiet = input.minutes.filter { $0.time >= dayStart && $0.time < dayEnd && !moving.contains(minuteKey($0.time)) }
        let awake = awakeWindows(quiet, activities: input.activities)
        let earlierStress = history.prefix(stressBaselineDays).compactMap(\.stressBaseline)
        let asleep = asleepWindows(quiet, activities: input.activities)
        let earlierNightStress = history.prefix(stressBaselineDays).compactMap(\.sleepStressBaseline)

        return DaySummary(
            day: input.day,
            recovery: recovery,
            dayStrain: dayStrain,
            sleepPerformance: performance,
            sleepHours: sleepHours,
            sleepNeedHours: need.total,
            hrv: hrv,
            restingHeartRate: restingHR,
            respiratoryRate: breathing,
            steps: input.steps,
            calories: burn?.total,
            restingCalories: burn?.resting,
            vo2Max: vo2Max,
            bloodOxygen: bloodOxygen,
            skinTemperature: skinTemperature,
            stress: stress(awake, earlier: Array(earlierStress), calendar: calendar),
            activities: activities,
            sleep: sleepDetail,
            zoneMinutes: dayMinutes.count >= minimumMinutes ? HeartZones.minutes(heartRates: dayMinutes.map(\.bpm), maxHeartRate: maxHR) : nil,
            isDemo: false,
            awakeRestingHeartRate: awakeResting,
            awakeHRV: awakeHRV,
            recoveryNights: recovery == nil ? nil : min(earlierNights.count, HRVReadiness.baselineNights),
            nights: earlierNights.count + (hrv != nil && restingHR != nil ? 1 : 0),
            stressBaseline: Baseline(values: awake.map { $0.bpm }),
            sleepStress: stress(asleep, earlier: Array(earlierNightStress), usual: StressMonitor.usualAsleep, calendar: calendar),
            sleepStressBaseline: Baseline(values: asleep.map { $0.bpm }),
            sleepNeed: need,
            recoverySignals: signals
        )
    }

    /// Nights with a breathing rate or skin temperature needed before it counts in recovery.
    static let extraSignalNights = 4
    /// The most one signal can say, in wobbles: one odd reading never decides the score alone.
    static let signalLimit = 3.0

    /// What recovery weighs, from the second night on (see `HRVReadiness.earlyBaseline` for how the first ones stay
    /// careful). HRV goes in as ln RMSSD, blended with the 7-night average; the baselines are the 30 nights before.
    /// `earlier`: the nights with both measured, newest first.
    static func recoverySignals(hrv: Double?, restingHR: Double?, sleepPerformance: Double?, breathing: Double? = nil,
                                temperature: Double? = nil, earlier: [DaySummary]) -> RecoverySignals? {
        guard let hrv, let restingHR else { return nil }
        let earlierHRV = earlier.compactMap(\.hrv)
        let nights = earlier.prefix(HRVReadiness.baselineNights)
        guard let hrvBase = HRVReadiness.earlyBaseline(earlierHRV.prefix(HRVReadiness.baselineNights).compactMap(HRVReadiness.ln),
                                                       typicalSpread: HRVReadiness.typicalLnSpread),
              let hrvToday = HRVReadiness.blended(lastNight: hrv, earlier: earlierHRV),
              let rhrBase = HRVReadiness.earlyBaseline(nights.compactMap(\.restingHeartRate),
                                                       typicalSpread: HRVReadiness.typicalRestingSpread) else { return nil }
        let sleepBase = HRVReadiness.earlyBaseline(nights.compactMap(\.sleepPerformance), typicalSpread: HRVReadiness.typicalSleepSpread)
            ?? Baseline(mean: 85, standardDeviation: 10)
        /// How far above your usual, 0 while there's nothing to compare.
        func above(_ value: Double?, _ values: [Double], typicalSpread: Double) -> Double {
            guard let value, values.count >= extraSignalNights,
                  let base = HRVReadiness.earlyBaseline(values, typicalSpread: typicalSpread) else { return 0 }
            return Statistics.clamp(base.zScore(value), -signalLimit, signalLimit)
        }
        return RecoverySignals(
            hrv: hrvBase.zScore(hrvToday),
            restingHeartRate: -rhrBase.zScore(restingHR),
            sleep: sleepBase.zScore(sleepPerformance ?? sleepBase.mean),
            breathing: -above(breathing, nights.compactMap(\.respiratoryRate), typicalSpread: HRVReadiness.typicalBreathingSpread),
            // Only warmer than usual counts against you. A cold bedroom isn't illness.
            temperature: -max(0, above(temperature, nights.compactMap(\.skinTemperature), typicalSpread: HRVReadiness.typicalTemperatureSpread))
        )
    }

    /// Average movement in a minute (in g) from which you're walking around. Sitting and desk work stay under it.
    static let movingMotion = 0.2

    /// The minutes you moved around in (see `minuteKey`). Empty without motion data.
    static func movingMinutes(_ body: some Sequence<BodySample>) -> Set<Int> {
        var sums: [Int: (motion: Double, count: Int)] = [:]
        for sample in body {
            let key = minuteKey(sample.time)
            let current = sums[key] ?? (0, 0)
            sums[key] = (current.motion + sample.motion, current.count + 1)
        }
        return Set(sums.filter { $0.value.motion / Double($0.value.count) > movingMotion }.keys)
    }

    private static func minuteKey(_ time: Date) -> Int { Int((time.timeIntervalSince1970 / 60).rounded(.down)) }

    /// Average heart rate per 15 minutes while awake and not working out, oldest first.
    static func awakeWindows(_ minutes: [MinuteHeartRate], activities: [ActivitySummary]) -> [(start: Date, bpm: Double)] {
        let busy = activities.map { ($0.start, $0.end) }
        return quarters(minutes.filter { minute in !busy.contains { minute.time >= $0.0 && minute.time < $0.1 } })
    }

    /// Average heart rate per 15 minutes of sleep and naps, oldest first.
    static func asleepWindows(_ minutes: [MinuteHeartRate], activities: [ActivitySummary]) -> [(start: Date, bpm: Double)] {
        let rests = activities.filter(\.kind.isRest)
        return quarters(minutes.filter { minute in rests.contains { minute.time >= $0.start && minute.time < $0.end } })
    }

    private static func quarters(_ minutes: [MinuteHeartRate]) -> [(start: Date, bpm: Double)] {
        let windows = Dictionary(grouping: minutes) { Int($0.time.timeIntervalSinceReferenceDate / 900) }
        return windows.values.filter { $0.count >= 5 }.compactMap { window -> (start: Date, bpm: Double)? in
            guard let start = window.map(\.time).min(), let mean = Statistics.mean(window.map(\.bpm)) else { return nil }
            return (start, mean)
        }.sorted { $0.start < $1.start }
    }

    /// Stress per 15 minutes: heart rate against your normal of the days before. Awake is compared with awake, asleep with asleep.
    /// With fewer than 3 earlier days it can only compare the day with itself. That always averages `usual`, however
    /// stressful the day was, so the screens call it calibrating until then.
    static func stress(_ windows: [(start: Date, bpm: Double)], earlier: [Baseline], usual: Double = StressMonitor.usualAwake,
                       calendar: Calendar) -> [StressPoint] {
        guard let normal = earlier.count >= Calibration.stressNights - 1 ? pooled(earlier) : Baseline(values: windows.map { $0.bpm }) else { return [] }
        let flatHRV = Baseline(mean: 0, standardDeviation: 0)
        return windows.compactMap { window in
            guard let score = StressMonitor.score(heartRate: window.bpm, hrv: 0, heartRateBaseline: normal, hrvBaseline: flatHRV, isMoving: false,
                                                  usual: usual) else { return nil }
            let parts = calendar.dateComponents([.hour, .minute], from: window.start)
            return StressPoint(minuteOfDay: (parts.hour ?? 0) * 60 + (parts.minute ?? 0) / 15 * 15, value: (score * 10).rounded() / 10)
        }
    }

    /// Several days as one normal: the wobble inside the days plus the wobble between them.
    static func pooled(_ days: [Baseline]) -> Baseline? {
        guard let mean = Statistics.mean(days.map(\.mean)),
              let inside = Statistics.mean(days.map { $0.standardDeviation * $0.standardDeviation }),
              let between = Statistics.mean(days.map { ($0.mean - mean) * ($0.mean - mean) }) else { return nil }
        return Baseline(mean: mean, standardDeviation: (inside + between).squareRoot())
    }
}
