import Foundation

public enum SleepGoal: String, CaseIterable, Sendable, Codable {
    case peak
    case perform
    case getBy

    /// Share of your sleep need this goal aims for.
    public var fraction: Double {
        switch self {
        case .peak: return 1.0
        case .perform: return 0.85
        case .getBy: return 0.70
        }
    }

    public var title: String {
        switch self {
        case .peak: return "Peak"
        case .perform: return "Perform"
        case .getBy: return "Get by"
        }
    }
}

public enum SleepPlanner {
    public struct NeedInputs: Equatable, Sendable {
        public var baselineHours: Double
        public var dayStrain: Double
        public var typicalStrain: Double
        public var sleepDebtHours: Double
        public var napHours: Double

        public init(baselineHours: Double = 8, dayStrain: Double = 0, typicalStrain: Double = 0, sleepDebtHours: Double = 0, napHours: Double = 0) {
            self.baselineHours = baselineHours
            self.dayStrain = dayStrain
            self.typicalStrain = typicalStrain
            self.sleepDebtHours = sleepDebtHours
            self.napHours = napHours
        }
    }

    /// Minutes of extra sleep per strain point above a normal day.
    public static let minutesPerExtraStrain = 5.0
    /// Share of sleep debt paid back tonight.
    public static let debtPaybackShare = 0.5

    /// Hours of sleep you need tonight.
    public static func sleepNeed(_ inputs: NeedInputs) -> Double {
        let strainExtra = max(0, inputs.dayStrain - inputs.typicalStrain) * minutesPerExtraStrain / 60
        let debt = max(0, inputs.sleepDebtHours) * debtPaybackShare
        let need = inputs.baselineHours + strainExtra + debt - max(0, inputs.napHours)
        return Statistics.clamp(need, 0, 14)
    }

    /// Hours to spend in bed to sleep `needHours × goal` at the given efficiency.
    public static func timeInBed(needHours: Double, goal: SleepGoal, efficiency: Double) -> Double {
        guard efficiency > 0 else { return needHours * goal.fraction }
        return needHours * goal.fraction / min(efficiency, 1)
    }

    /// bedtime = alarm − time in bed − time to fall asleep.
    public static func recommendedBedtime(
        wakeAt alarm: Date,
        needHours: Double,
        goal: SleepGoal,
        efficiency: Double = 0.9,
        minutesToFallAsleep: Double = 15
    ) -> Date {
        let inBed = timeInBed(needHours: needHours, goal: goal, efficiency: efficiency)
        return alarm.addingTimeInterval(-(inBed * 3600 + minutesToFallAsleep * 60))
    }

    /// Sleep performance 0–100%: hours slept ÷ hours needed, capped at 100%.
    public static func performance(sleptHours: Double, needHours: Double) -> Double {
        guard needHours > 0 else { return 0 }
        return Statistics.clamp(sleptHours / needHours, 0, 1) * 100
    }
}

/// Sunrise and sunset from the NOAA solar equations. Works offline.
public enum SolarCalculator {
    /// Sunset for the calendar day containing `day` in `timeZone`.
    /// Returns `nil` when the sun does not set or rise that day (polar day or night).
    public static func sunset(on day: Date, latitude: Double, longitude: Double, timeZone: TimeZone) -> Date? {
        event(on: day, latitude: latitude, longitude: longitude, timeZone: timeZone, isSunset: true)
    }

    public static func sunrise(on day: Date, latitude: Double, longitude: Double, timeZone: TimeZone) -> Date? {
        event(on: day, latitude: latitude, longitude: longitude, timeZone: timeZone, isSunset: false)
    }

    private static func event(on day: Date, latitude: Double, longitude: Double, timeZone: TimeZone, isSunset: Bool) -> Date? {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone
        let parts = local.dateComponents([.year, .month, .day], from: day)

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        guard let midnightUTC = utc.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) else {
            return nil
        }

        // Julian day at noon UTC of that date.
        let julianDay = midnightUTC.timeIntervalSince1970 / 86400 + 2_440_587.5 + 0.5
        let t = (julianDay - 2_451_545) / 36525

        let meanLongitude = (280.46646 + t * (36000.76983 + t * 0.0003032)).truncatingRemainder(dividingBy: 360)
        let meanAnomaly = 357.52911 + t * (35999.05029 - 0.0001537 * t)
        let eccentricity = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let center = sin(radians(meanAnomaly)) * (1.914602 - t * (0.004817 + 0.000014 * t))
            + sin(radians(2 * meanAnomaly)) * (0.019993 - 0.000101 * t)
            + sin(radians(3 * meanAnomaly)) * 0.000289
        let trueLongitude = meanLongitude + center
        let omega = 125.04 - 1934.136 * t
        let apparentLongitude = trueLongitude - 0.00569 - 0.00478 * sin(radians(omega))
        let meanObliquity = 23 + (26 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60) / 60
        let obliquity = meanObliquity + 0.00256 * cos(radians(omega))
        let declination = asin(sin(radians(obliquity)) * sin(radians(apparentLongitude)))

        let y = pow(tan(radians(obliquity / 2)), 2)
        let l0 = radians(meanLongitude)
        let m = radians(meanAnomaly)
        let equationOfTime = 4 * degrees(
            y * sin(2 * l0) - 2 * eccentricity * sin(m) + 4 * eccentricity * y * sin(m) * cos(2 * l0)
                - 0.5 * y * y * sin(4 * l0) - 1.25 * eccentricity * eccentricity * sin(2 * m)
        )

        let lat = radians(latitude)
        let cosHourAngle = cos(radians(90.833)) / (cos(lat) * cos(declination)) - tan(lat) * tan(declination)
        guard cosHourAngle >= -1, cosHourAngle <= 1 else { return nil }
        let hourAngle = degrees(acos(cosHourAngle))

        let solarNoonMinutes = 720 - 4 * longitude - equationOfTime
        let minutes = solarNoonMinutes + (isSunset ? 4 : -4) * hourAngle
        return midnightUTC.addingTimeInterval(minutes * 60)
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }
    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }
}
