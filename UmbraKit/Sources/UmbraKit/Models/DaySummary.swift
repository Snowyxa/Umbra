import Foundation

/// Everything the dashboard shows for one day. Every number is optional:
/// a missing number is shown as "—" instead of a guess.
public struct DaySummary: Equatable, Sendable, Codable {
    public var day: DayKey
    /// 0–100
    public var recovery: Double?
    /// 0–21
    public var dayStrain: Double?
    /// 0–100
    public var sleepPerformance: Double?
    public var sleepHours: Double?
    public var sleepNeedHours: Double?
    public var hrv: Double?
    public var restingHeartRate: Double?
    public var respiratoryRate: Double?
    public var steps: Int?
    /// Everything burned: resting plus active.
    public var calories: Double?
    /// The resting part of `calories`.
    public var restingCalories: Double?
    public var vo2Max: Double?
    /// Blood oxygen during sleep, %.
    public var bloodOxygen: Double?
    /// Average skin temperature during sleep, °C.
    public var skinTemperature: Double?
    public var stress: [StressPoint]
    public var activities: [ActivitySummary]
    /// Last night in detail (when there's enough heart rate for it).
    public var sleep: SleepDetail?
    /// Minutes in heart-rate zones 1–5 over the day.
    public var zoneMinutes: [Int]?
    /// True when this day was made up by the demo generator, not measured.
    public var isDemo: Bool
    /// With no night recorded: resting heart rate and HRV from the calmest awake minutes.
    /// Shown instead, but never used for recovery (that compares nights with nights).
    public var awakeRestingHeartRate: Double?
    public var awakeHRV: Double?
    /// Earlier nights recovery was compared with. A few = an early estimate.
    public var recoveryNights: Int?
    /// Nights measured so far, this one included (see `Calibration`). nil = not counted.
    public var nights: Int?
    /// Your awake heart rate this day (per 15 minutes), so later days can compare their stress with it.
    public var stressBaseline: Baseline?
    /// What `sleepNeedHours` is made of.
    public var sleepNeed: SleepNeed?

    public init(
        day: DayKey,
        recovery: Double? = nil,
        dayStrain: Double? = nil,
        sleepPerformance: Double? = nil,
        sleepHours: Double? = nil,
        sleepNeedHours: Double? = nil,
        hrv: Double? = nil,
        restingHeartRate: Double? = nil,
        respiratoryRate: Double? = nil,
        steps: Int? = nil,
        calories: Double? = nil,
        restingCalories: Double? = nil,
        vo2Max: Double? = nil,
        bloodOxygen: Double? = nil,
        skinTemperature: Double? = nil,
        stress: [StressPoint] = [],
        activities: [ActivitySummary] = [],
        sleep: SleepDetail? = nil,
        zoneMinutes: [Int]? = nil,
        isDemo: Bool = false,
        awakeRestingHeartRate: Double? = nil,
        awakeHRV: Double? = nil,
        recoveryNights: Int? = nil,
        nights: Int? = nil,
        stressBaseline: Baseline? = nil,
        sleepNeed: SleepNeed? = nil
    ) {
        self.nights = nights
        self.stressBaseline = stressBaseline
        self.sleepNeed = sleepNeed
        self.recoveryNights = recoveryNights
        self.awakeRestingHeartRate = awakeRestingHeartRate
        self.awakeHRV = awakeHRV
        self.day = day
        self.recovery = recovery
        self.dayStrain = dayStrain
        self.sleepPerformance = sleepPerformance
        self.sleepHours = sleepHours
        self.sleepNeedHours = sleepNeedHours
        self.hrv = hrv
        self.restingHeartRate = restingHeartRate
        self.respiratoryRate = respiratoryRate
        self.steps = steps
        self.calories = calories
        self.restingCalories = restingCalories
        self.vo2Max = vo2Max
        self.bloodOxygen = bloodOxygen
        self.skinTemperature = skinTemperature
        self.stress = stress
        self.activities = activities
        self.sleep = sleep
        self.zoneMinutes = zoneMinutes
        self.isDemo = isDemo
    }

    /// Green, yellow or red. nil (grey) while recovery is still calibrating, like WHOOP's first days.
    public var recoveryZone: RecoveryZone? {
        calibration(Calibration.recoveryNights).isDone ? recovery.map(RecoveryZone.init(score:)) : nil
    }

    /// Resting heart rate to show: from sleep, or else from the calmest awake minutes.
    public var shownRestingHeartRate: Double? { restingHeartRate ?? awakeRestingHeartRate }
    /// HRV to show: from sleep, or else from the calmest awake minutes.
    public var shownHRV: Double? { hrv ?? awakeHRV }

    /// The extra from moving: what's left of `calories` without the resting part.
    public var activeCalories: Double? {
        guard let calories, let restingCalories else { return nil }
        return max(0, calories - restingCalories)
    }

    public var averageStress: Double? {
        Statistics.mean(stress.map(\.value))
    }
}

/// One stress reading: minutes after midnight and a score from 0 to 3.
public struct StressPoint: Equatable, Sendable, Codable, Identifiable {
    public var minuteOfDay: Int
    public var value: Double
    public var id: Int { minuteOfDay }

    public init(minuteOfDay: Int, value: Double) {
        self.minuteOfDay = minuteOfDay
        self.value = value
    }
}

public struct ActivitySummary: Equatable, Sendable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case sleep, nap
        case tennis, padel, volleyball, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching
        case activity

        public var title: String {
            switch self {
            case .sleep: return "Sleep"
            case .nap: return "Nap"
            case .tennis: return "Tennis"
            case .padel: return "Padel"
            case .volleyball: return "Volleyball"
            case .weightlifting: return "Weightlifting"
            case .running: return "Running"
            case .walking: return "Walking"
            case .biking: return "Biking"
            case .cycling: return "Cycling"
            case .swimming: return "Swimming"
            case .hiking: return "Hiking"
            case .football: return "Football"
            case .basketball: return "Basketball"
            case .yoga: return "Yoga"
            case .stretching: return "Stretching"
            case .activity: return "Activity"
            }
        }

        /// Sleep and naps: rest, counted towards sleep, not strain.
        public var isRest: Bool { self == .sleep || self == .nap }

        /// Kinds you can pick when adding a workout (rest kinds first).
        public static var pickable: [Kind] { allCases }

        /// Finds a kind in plain words ("played tennis", "gym", "a run").
        public static func find(in text: String) -> Kind? {
            let lower = text.lowercased()
            let words: [(Kind, [String])] = [
                (.nap, ["nap", "napped", "dutje"]),
                (.sleep, ["slept", "sleep", "sleeping", "bed", "geslapen"]),
                (.padel, ["padel"]),
                (.tennis, ["tennis"]),
                (.volleyball, ["volleyball", "volley", "volleybal"]),
                (.weightlifting, ["weightlifting", "weights", "gym", "lifting", "lifted", "fitness", "strength", "legs", "leg", "chest", "arms", "shoulders", "squat", "squats", "deadlift", "deadlifts", "bench", "push", "pull"]),
                (.running, ["running", "run", "ran", "jog", "jogging", "gelopen"]),
                (.walking, ["walking", "walk", "walked", "wandeling"]),
                // Getting somewhere by bike, against cycling as a sport.
                (.cycling, ["cycling", "cycled", "cyclist", "wielrennen", "koersen", "spinning"]),
                (.biking, ["bike", "biked", "biking", "bicycle", "fiets", "fietsen", "gefietst"]),
                (.swimming, ["swimming", "swim", "swam", "zwemmen"]),
                (.hiking, ["hiking", "hike", "hiked"]),
                (.football, ["football", "soccer", "voetbal"]),
                (.basketball, ["basketball"]),
                (.yoga, ["yoga"]),
                (.stretching, ["stretching", "stretch", "stretched", "mobility"]),
                (.activity, ["workout", "activity", "training", "trained", "exercise", "sport"])
            ]
            let tokens = Set(lower.split { !$0.isLetter }.map(String.init))
            for (kind, names) in words where names.contains(where: { tokens.contains($0) }) {
                return kind
            }
            return nil
        }
    }

    public var id: String
    public var kind: Kind
    public var start: Date
    public var end: Date
    public var strain: Double
    public var averageHeartRate: Int
    public var maxHeartRate: Int
    /// Active kcal: the extra on top of resting, worked out with the day (see `DayBuilder`).
    public var calories: Double
    public var wasAutoDetected: Bool
    /// How much the wrist moved on average, in g. Every sport has its own: this tells tennis from a bike ride
    /// at the same heart rate. nil when the band sent no motion.
    public var averageMotion: Double?

    public init(id: String, kind: Kind, start: Date, end: Date, strain: Double, averageHeartRate: Int, maxHeartRate: Int, calories: Double, wasAutoDetected: Bool, averageMotion: Double? = nil) {
        self.averageMotion = averageMotion
        self.id = id
        self.kind = kind
        self.start = start
        self.end = end
        self.strain = strain
        self.averageHeartRate = averageHeartRate
        self.maxHeartRate = maxHeartRate
        self.calories = calories
        self.wasAutoDetected = wasAutoDetected
    }

    public var durationMinutes: Int { max(0, Int((end.timeIntervalSince(start) / 60).rounded())) }

    /// The day an activity counts for: sleep counts for the morning you wake up, the rest for the day it started.
    public func day(calendar: Calendar) -> DayKey {
        DayKey(kind.isRest ? end : start, calendar: calendar)
    }

    /// True when the other range covers more than half of this one.
    public func isMostlyCovered(by otherStart: Date, end otherEnd: Date) -> Bool {
        let overlap = min(end, otherEnd).timeIntervalSince(max(start, otherStart))
        return overlap > 0 && overlap > end.timeIntervalSince(start) / 2
    }

    /// True when the two overlap by more than half of the shorter one.
    public func mostlyOverlaps(start otherStart: Date, end otherEnd: Date) -> Bool {
        let overlap = min(end, otherEnd).timeIntervalSince(max(start, otherStart))
        let shorter = min(end.timeIntervalSince(start), otherEnd.timeIntervalSince(otherStart))
        return overlap > 0 && overlap > shorter / 2
    }
}

public struct UserProfile: Equatable, Sendable, Codable {
    public var name: String
    public var birthYear: Int
    public var sex: Sex
    public var heightCm: Double
    public var weightKg: Double
    /// Highest heart rate seen. `nil` until measured; then the Tanaka estimate is used.
    public var measuredMaxHeartRate: Double?
    /// Fat, muscle and bone % from the latest weigh-in, when known.
    public var bodyComposition: BodyComposition?

    public init(name: String = "", birthYear: Int = 2003, sex: Sex = .male, heightCm: Double = 180, weightKg: Double = 75, measuredMaxHeartRate: Double? = nil) {
        self.name = name
        self.birthYear = birthYear
        self.sex = sex
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.measuredMaxHeartRate = measuredMaxHeartRate
    }

    public func age(on date: Date, calendar: Calendar) -> Int {
        max(0, (calendar.dateComponents([.year], from: date).year ?? birthYear) - birthYear)
    }

    public func maxHeartRate(on date: Date, calendar: Calendar) -> Double {
        let estimate = MaxHeartRate.estimated(age: age(on: date, calendar: calendar))
        return max(measuredMaxHeartRate ?? 0, estimate)
    }

    /// Two initials for the profile button, e.g. "SN". Falls back to "U".
    public var initials: String {
        let letters = name.split(separator: " ").compactMap(\.first).prefix(2)
        return letters.isEmpty ? "U" : String(letters).uppercased()
    }
}

/// What the app knows about the band right now.
public struct BandStatus: Equatable, Sendable {
    public enum Connection: Equatable, Sendable {
        case bluetoothOff
        case searching
        case connecting
        case connected
        case disconnected
    }

    public var connection: Connection
    public var batteryPercent: Double?
    public var isCharging: Bool
    public var liveHeartRate: Int?
    public var lastSync: Date?

    public init(connection: Connection = .disconnected, batteryPercent: Double? = nil, isCharging: Bool = false, liveHeartRate: Int? = nil, lastSync: Date? = nil) {
        self.connection = connection
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
        self.liveHeartRate = liveHeartRate
        self.lastSync = lastSync
    }

    public func applying(_ update: BatteryUpdate) -> BandStatus {
        var copy = self
        if let percentage = update.percentage { copy.batteryPercent = percentage }
        if let charging = update.isCharging { copy.isCharging = charging }
        return copy
    }
}
