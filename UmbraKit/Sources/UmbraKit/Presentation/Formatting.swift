import Foundation

/// Turns numbers into the short labels the screens show.
public enum Format {
    public static let missing = "—"

    /// 73.4 → "73%"
    public static func percent(_ value: Double?) -> String {
        guard let value, value.isFinite else { return missing }
        return "\(Int(value.rounded()))%"
    }

    /// 12.44 → "12.4"
    public static func oneDecimal(_ value: Double?) -> String {
        guard let value, value.isFinite else { return missing }
        let tenths = Int((value * 10).rounded())
        let sign = tenths < 0 ? "-" : ""
        return "\(sign)\(abs(tenths) / 10).\(abs(tenths) % 10)"
    }

    /// 7.55 hours → "7:33"
    public static func hoursMinutes(_ hours: Double?) -> String {
        guard let hours, hours >= 0, hours.isFinite else { return missing }
        let totalMinutes = Int((hours * 60).rounded())
        let minutes = totalMinutes % 60
        return "\(totalMinutes / 60):\(minutes < 10 ? "0" : "")\(minutes)"
    }

    /// Whole number with grouping, e.g. 8412 → "8,412" (en_US) or "8.412" (nl_NL).
    public static func integer(_ value: Double?, locale: Locale) -> String {
        guard let value, value.isFinite else { return missing }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value.rounded())) ?? "\(Int(value.rounded()))"
    }

    /// Clock time such as "23:11" or "11:11 PM".
    public static func clock(_ date: Date?, timeZone: TimeZone, uses24Hour: Bool) -> String {
        guard let date else { return missing }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = parts.minute ?? 0
        let minuteText = minute < 10 ? "0\(minute)" : "\(minute)"
        if uses24Hour {
            return "\(hour < 10 ? "0" : "")\(hour):\(minuteText)"
        }
        let twelve = hour % 12 == 0 ? 12 : hour % 12
        return "\(twelve):\(minuteText) \(hour < 12 ? "AM" : "PM")"
    }
}

/// The little band icon with the battery level in the top-right corner.
public struct BatteryIndicator: Equatable, Sendable {
    public enum Level: Equatable, Sendable {
        case unknown, low, medium, high
    }

    public var fill: Double
    public var level: Level
    public var label: String
    public var isCharging: Bool

    public init(percent: Double?, isCharging: Bool) {
        self.isCharging = isCharging
        guard let percent else {
            fill = 0
            level = .unknown
            label = Format.missing
            return
        }
        let clamped = Statistics.clamp(percent, 0, 100)
        fill = clamped / 100
        label = Format.percent(clamped)
        switch clamped {
        case ..<20: level = .low
        case ..<50: level = .medium
        default: level = .high
        }
    }
}
