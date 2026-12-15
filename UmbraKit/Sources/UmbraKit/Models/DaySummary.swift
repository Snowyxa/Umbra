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
    public var calories: Double?
    public var vo2Max: Double?
    /// Blood oxygen during sleep, %.
    public var bloodOxygen: Double?
    /// Average skin temperature during sleep, °C.
    public var skinTemperature: Double?
    public var stress: [StressPoint]
    public var activities: [ActivitySummary]
    /// True when this day was made up by the demo generator, not measured.
    public var isDemo: Bool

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
        vo2Max: Double? = nil,
        bloodOxygen: Double? = nil,
        skinTemperature: Double? = nil,
        stress: [StressPoint] = [],
        activities: [ActivitySummary] = [],
        isDemo: Bool = false
    ) {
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
        self.vo2Max = vo2Max
        self.bloodOxygen = bloodOxygen
        self.skinTemperature = skinTemperature
        self.stress = stress
        self.activities = activities
        self.isDemo = isDemo
    }

    public var recoveryZone: RecoveryZone? { recovery.map(RecoveryZone.init(score:)) }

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
        case tennis, weightlifting, running, walking, cycling, activity

        public var title: String {
            switch self {
            case .tennis: return "Tennis"
            case .weightlifting: return "Weightlifting"
            case .running: return "Running"
            case .walking: return "Walking"
            case .cycling: return "Cycling"
            case .activity: return "Activity"
            }
        }
    }

    public var id: String
    public var kind: Kind
    public var start: Date
    public var end: Date
    public var strain: Double
    public var averageHeartRate: Int
    public var maxHeartRate: Int
    public var calories: Double
    public var wasAutoDetected: Bool

    public init(id: String, kind: Kind, start: Date, end: Date, strain: Double, averageHeartRate: Int, maxHeartRate: Int, calories: Double, wasAutoDetected: Bool) {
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
}

public struct UserProfile: Equatable, Sendable, Codable {
    public var name: String
    public var birthYear: Int
    public var sex: Sex
    public var heightCm: Double
    public var weightKg: Double
    /// Highest heart rate seen. `nil` until measured; then the Tanaka estimate is used.
    public var measuredMaxHeartRate: Double?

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
