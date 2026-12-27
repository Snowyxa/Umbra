import Foundation

/// What a gym scale (bioimpedance) says your body is made of, as % of body weight.
/// Every part is optional: fill in what your scale shows.
public struct BodyComposition: Equatable, Sendable, Codable {
    public var fatPercent: Double?
    public var musclePercent: Double?
    public var bonePercent: Double?

    public init(fatPercent: Double? = nil, musclePercent: Double? = nil, bonePercent: Double? = nil) {
        self.fatPercent = fatPercent
        self.musclePercent = musclePercent
        self.bonePercent = bonePercent
    }

    public static let fatRange = 3.0...60.0
    public static let muscleRange = 15.0...65.0
    public static let boneRange = 1.0...8.0

    public var isEmpty: Bool { fatPercent == nil && musclePercent == nil && bonePercent == nil }

    /// Each part is in a believable range and together they're at most 100%.
    public var isValid: Bool {
        if let fat = fatPercent, !Self.fatRange.contains(fat) { return false }
        if let muscle = musclePercent, !Self.muscleRange.contains(muscle) { return false }
        if let bone = bonePercent, !Self.boneRange.contains(bone) { return false }
        return (fatPercent ?? 0) + (musclePercent ?? 0) + (bonePercent ?? 0) <= 100
    }

    public func fatKg(weightKg: Double) -> Double? { fatPercent.map { weightKg * $0 / 100 } }
    /// Fat-free mass: everything that isn't fat (muscle, bone, organs, water).
    public func leanKg(weightKg: Double) -> Double? { fatPercent.map { weightKg * (1 - $0 / 100) } }
    public func muscleKg(weightKg: Double) -> Double? { musclePercent.map { weightKg * $0 / 100 } }
}

/// One visit to the scale.
public struct WeighIn: Equatable, Sendable, Codable, Identifiable {
    public var date: Date
    public var weightKg: Double
    public var composition: BodyComposition
    public var id: Date { date }

    public init(date: Date, weightKg: Double, composition: BodyComposition = .init()) {
        self.date = date
        self.weightKg = weightKg
        self.composition = composition
    }
}

/// Calories, the precise way.
///
/// Big picture: a day's burn = resting burn (the body just staying alive) + extra from moving.
/// - Resting: with your fat % known, Cunningham (built on fat-free mass: more muscle, more burn).
///   Without it, ten Haaf's weight-based equation. Both did best for athletes in a 2023
///   meta-analysis of resting-burn equations.
/// - Moving with heart rate: Keytel. With a VO₂ max estimate it uses Keytel's fitter version,
///   because fitter people burn less at the same heart rate.
/// - Moving without heart rate (band not connected): the activity's MET value, or steps.
public enum Energy {
    public enum RestingMethod: String, Sendable {
        case cunningham = "Cunningham (fat-free mass)"
        case tenHaaf = "ten Haaf (weight, height, age)"
    }

    /// Resting burn per day in kcal, and which equation was used.
    public static func restingPerDay(weightKg: Double, heightCm: Double, age: Int, sex: Sex,
                                     composition: BodyComposition?) -> (kcal: Double, method: RestingMethod) {
        if let composition, composition.isValid, let lean = composition.leanKg(weightKg: weightKg) {
            return (500 + 22 * lean, .cunningham)
        }
        let kilojoules = 49.940 * weightKg + 2459.053 * heightCm / 100 - 34.014 * Double(age)
            + (sex == .male ? 799.257 : 0) + 122.502
        return (kilojoules / 4.184, .tenHaaf)
    }

    public static func restingPerDay(_ profile: UserProfile, age: Int) -> Double {
        restingPerDay(weightKg: profile.weightKg, heightCm: profile.heightCm, age: age, sex: profile.sex,
                      composition: profile.bodyComposition).kcal
    }

    /// Burn per minute from heart rate (Keytel 2005), in kcal. Uses VO₂ max when known.
    public static func activePerMinute(heartRate: Double, weightKg: Double, age: Int, sex: Sex, vo2Max: Double?) -> Double {
        guard let vo2Max else {
            return Calories.activePerMinute(heartRate: heartRate, weightKg: weightKg, age: age, sex: sex)
        }
        let kilojoules: Double
        switch sex {
        case .male:
            kilojoules = -95.7735 + 0.634 * heartRate + 0.404 * vo2Max + 0.394 * weightKg + 0.271 * Double(age)
        case .female:
            kilojoules = -59.3954 + 0.45 * heartRate + 0.380 * vo2Max + 0.103 * weightKg + 0.274 * Double(age)
        }
        return max(0, kilojoules / 4.184)
    }

    /// Your personal "flex point": below this share of your heart-rate reserve, heart rate says little
    /// about burn (sitting, standing, stress), so those minutes count as resting. Flex-HR method.
    public static let flexShare = 0.3

    /// Burn per minute calibrated to you: the share of your heart-rate reserve matches the share of
    /// your oxygen reserve (Swain 1997, used in ACSM guidelines), and 1 litre of oxygen ≈ 5 kcal.
    /// Research on heart-rate calories keeps finding that calibrating to the person (resting HR,
    /// max HR, fitness) is what makes the biggest difference. Returns nil below the flex point.
    public static func calibratedPerMinute(heartRate: Double, restingHeartRate: Double, maxHeartRate: Double,
                                           vo2Max: Double, weightKg: Double) -> Double? {
        let reserve = maxHeartRate - restingHeartRate
        guard reserve > 0, vo2Max > 3.5, weightKg > 0 else { return nil }
        let share = Statistics.clamp((heartRate - restingHeartRate) / reserve, 0, 1)
        guard share >= flexShare else { return nil }
        let vo2 = 3.5 + share * (vo2Max - 3.5)   // ml O₂ per kg per minute
        return vo2 * weightKg / 1000 * 5
    }

    /// Hard weight lifting, 6 METs (Compendium of Physical Activities, "vigorous effort").
    static let hardLiftingMET = 6.0

    /// kcal for an activity from its MET value (1 MET ≈ 1 kcal per kg per hour).
    public static func metCalories(kind: ActivitySummary.Kind, minutes: Double, weightKg: Double) -> Double {
        kind.met * weightKg * minutes / 60
    }

    /// Extra kcal from walking steps, on top of resting burn: about 0.5 kcal per kg per km,
    /// with a step length of 0.415 × height.
    public static func stepCalories(steps: Int, weightKg: Double, heightCm: Double) -> Double {
        let kilometres = Double(steps) * 0.415 * heightCm / 100 / 1000
        return 0.5 * weightKg * kilometres
    }

    public struct DayInputs: Sendable {
        /// Minutes of the day so far (up to 1440).
        public var elapsedMinutes: Double
        public var minuteHeartRates: [Double]
        /// Activities with how many of their minutes have heart rate.
        public var activities: [(kind: ActivitySummary.Kind, minutes: Double, minutesWithHeartRate: Double)]
        public var steps: Int?
        /// What heart rate counts too much during lifting (see `Rates.active(kind:minuteHeartRates:)`).
        public var liftingExcess: Double

        public init(elapsedMinutes: Double, minuteHeartRates: [Double],
                    activities: [(kind: ActivitySummary.Kind, minutes: Double, minutesWithHeartRate: Double)] = [],
                    steps: Int? = nil, liftingExcess: Double = 0) {
            self.liftingExcess = liftingExcess
            self.elapsedMinutes = elapsedMinutes
            self.minuteHeartRates = minuteHeartRates
            self.activities = activities
            self.steps = steps
        }
    }

    /// What moving burns on top of resting, for one person on one day. The day and every activity in it
    /// use the same rates, so an activity is always a part of the day's active calories.
    /// With `restingHeartRate`, `maxHeartRate` and `vo2Max` known it uses your calibrated burn
    /// (see `calibratedPerMinute`); otherwise Keytel above a fixed 90 bpm.
    public struct Rates: Sendable {
        public var profile: UserProfile
        public var age: Int
        public var vo2Max: Double?
        public var restingHeartRate: Double?
        public var maxHeartRate: Double?
        public var activeThreshold = 90.0

        public init(profile: UserProfile, age: Int, vo2Max: Double?, restingHeartRate: Double? = nil, maxHeartRate: Double? = nil) {
            self.profile = profile
            self.age = age
            self.vo2Max = vo2Max
            self.restingHeartRate = restingHeartRate
            self.maxHeartRate = maxHeartRate
        }

        public var restingPerMinute: Double { Energy.restingPerDay(profile, age: age) / 1440 }

        /// Extra kcal of these minutes with heart rate, one value per minute.
        public func active(minuteHeartRates: [Double]) -> Double {
            let resting = restingPerMinute
            var total = 0.0
            if let rest = restingHeartRate, let peak = maxHeartRate, let vo2Max, peak > rest {
                for heartRate in minuteHeartRates {
                    guard let burn = Energy.calibratedPerMinute(heartRate: heartRate, restingHeartRate: rest, maxHeartRate: peak,
                                                                vo2Max: vo2Max, weightKg: profile.weightKg) else { continue }
                    total += max(0, burn - resting)
                }
            } else {
                for heartRate in minuteHeartRates where heartRate >= activeThreshold {
                    let burn = Energy.activePerMinute(heartRate: heartRate, weightKg: profile.weightKg, age: age, sex: profile.sex, vo2Max: vo2Max)
                    total += max(0, burn - resting)
                }
            }
            return total
        }

        /// The same for one activity. Lifting pushes your heart rate up without the oxygen use that normally goes with it
        /// (tensed muscles, held breath, rest between sets), so there it's limited to what hard lifting costs.
        public func active(kind: ActivitySummary.Kind, minuteHeartRates: [Double]) -> Double {
            let burn = active(minuteHeartRates: minuteHeartRates)
            guard kind.isLifting else { return burn }
            let most = max(0, max(Energy.hardLiftingMET, kind.met) * profile.weightKg / 60 - restingPerMinute) * Double(minuteHeartRates.count)
            return min(burn, most)
        }

        /// Extra kcal of an activity's minutes without heart rate (band not connected): from its MET value.
        public func active(kind: ActivitySummary.Kind, minutesWithoutHeartRate minutes: Double) -> Double {
            guard minutes > 0, !kind.isRest else { return 0 }
            return max(0, Energy.metCalories(kind: kind, minutes: 1, weightKg: profile.weightKg) - restingPerMinute) * minutes
        }
    }

    /// A day's burn so far, in whole kcal. The two parts always add up to the total.
    public struct Burn: Equatable, Sendable {
        /// What your body uses just staying alive.
        public var resting: Double
        /// The extra from moving.
        public var active: Double
        public var total: Double { resting + active }
    }

    public static func day(_ day: DayInputs, rates: Rates) -> Burn {
        let elapsed = min(1440, max(0, day.elapsedMinutes))
        let resting = elapsed * rates.restingPerMinute
        // Heart rate: every working minute adds what it burns above resting.
        var active = max(0, rates.active(minuteHeartRates: day.minuteHeartRates) - day.liftingExcess)

        var uncoveredActivityMinutes = 0.0
        for activity in day.activities where !activity.kind.isRest {
            let missing = max(0, activity.minutes - activity.minutesWithHeartRate)
            uncoveredActivityMinutes += missing
            active += rates.active(kind: activity.kind, minutesWithoutHeartRate: missing)
        }

        // Steps: only for the part of the day nothing else measured, so nothing counts twice.
        if let steps = day.steps, steps > 0, elapsed > 0 {
            let measured = Double(day.minuteHeartRates.count) + uncoveredActivityMinutes
            let share = max(0, 1 - measured / elapsed)
            active += stepCalories(steps: steps, weightKg: rates.profile.weightKg, heightCm: rates.profile.heightCm) * share
        }
        return Burn(resting: resting.rounded(), active: active.rounded())
    }
}
