import Foundation

/// What the pull-down banner and the Band page say about syncing.
public struct SyncStatus: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// Synced within the last 15 minutes: cloud with a check mark.
        case caughtUp
        /// Synced before, but not recently: cloud with a cross.
        case behind
        /// Never synced: cloud with a cross.
        case never
        /// Connected, but the band still holds data Umbra hasn't downloaded yet (orange, like WHOOP).
        case syncing
    }

    /// The small dot on the band icon, top right.
    public enum Dot: Equatable, Sendable {
        /// Connected and everything downloaded.
        case synced
        /// Connected, still downloading or not checked yet.
        case syncing
        case disconnected

        public static func make(connected: Bool, bandHasMore: Bool) -> Dot {
            guard connected else { return .disconnected }
            return bandHasMore ? .syncing : .synced
        }
    }

    public static let caughtUpWindow: TimeInterval = 15 * 60

    public var state: State
    public var title: String
    public var detail: String

    /// `bandHasMore`: connected and the band's memory isn't fully downloaded yet.
    public static func make(lastSync: Date?, now: Date, calendar: Calendar, uses24Hour: Bool, bandHasMore: Bool = false) -> SyncStatus {
        if bandHasMore {
            return SyncStatus(state: .syncing, title: "Syncing…", detail: "Your band still has data to send")
        }
        guard let lastSync else {
            return SyncStatus(state: .never, title: "Not synced yet", detail: "Connect your band to sync")
        }
        let label = lastSyncedLabel(lastSync, now: now, calendar: calendar, uses24Hour: uses24Hour)
        if now.timeIntervalSince(lastSync) <= caughtUpWindow {
            return SyncStatus(state: .caughtUp, title: "Data caught up", detail: "Synced \(label.lowercasedFirstWord)")
        }
        return SyncStatus(state: .behind, title: "Not synced", detail: "Last synced \(label.lowercasedFirstWord)")
    }

    /// "Today 10:42", "Yesterday 21:40", "Dec 10, 08:15" or "Never".
    public static func lastSyncedLabel(_ date: Date?, now: Date, calendar: Calendar, uses24Hour: Bool) -> String {
        guard let date else { return "Never" }
        let time = Format.clock(date, timeZone: calendar.timeZone, uses24Hour: uses24Hour)
        let day = DayKey(date, calendar: calendar)
        let today = DayKey(now, calendar: calendar)
        if day == today { return "Today \(time)" }
        if day == today.adding(days: -1, calendar: calendar) { return "Yesterday \(time)" }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: date)), \(time)"
    }
}

private extension String {
    /// "Today 10:42" → "today 10:42"; leaves "Dec 10, 08:15" alone.
    var lowercasedFirstWord: String {
        if hasPrefix("Today") || hasPrefix("Yesterday") {
            return prefix(1).lowercased() + dropFirst()
        }
        return "on \(self)"
    }
}

/// Settings the user changes in the app. Missing keys (from older versions) fall back to defaults,
/// so adding a setting never wipes the others.
/// The Health page's dot animation: a spiral galaxy, or a stellarator (a twisted fusion ring).
public enum VortexStyle: String, Codable, CaseIterable, Sendable {
    case galaxy
    case stellarator

    public var title: String { self == .galaxy ? "Vortex" : "Stellarator" }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var showDemoData = true
    public var alarmIsOn = true
    /// How hard the band buzzes for the alarm.
    public var alarmStrength: AlarmProtocol.Strength = .standard
    public var alarmHour = 7
    public var alarmMinute = 0
    public var sleepGoal: SleepGoal = .perform
    public var baselineSleepHours = 8.0
    public var bandName = "My band"
    public var broadcastHeartRate = false
    /// The Kitchen tab (recipes and "I ate this"). Off hides it; saved recipes stay.
    public var kitchenEnabled = true
    /// The EN | NL button on recipes, for Dutch shop names of ingredients. Off hides the button.
    public var dutchNamesEnabled = true
    /// The Companion remembers things you tell it (goals, schedule, injuries). Off: nothing new is saved or used.
    public var memoryEnabled = true
    /// The Coach may look things up on Wikipedia (only the search words are sent).
    public var webLookupEnabled = true
    /// The shape the dots flow in on the Health page.
    public var vortexStyle: VortexStyle = .galaxy
    /// How far the Health animation slopes towards you, in degrees (0 = seen from straight above).
    public var vortexTilt: Double = 60
    public static let vortexTiltRange: ClosedRange<Double> = 40...80
    /// The lines on Home's "My Dashboard", in order. Customize adds and removes them.
    public var dashboardMetrics: [DashboardMetric] = DashboardMetric.defaults

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        showDemoData = try container.decodeIfPresent(Bool.self, forKey: .showDemoData) ?? defaults.showDemoData
        alarmIsOn = try container.decodeIfPresent(Bool.self, forKey: .alarmIsOn) ?? defaults.alarmIsOn
        alarmStrength = (try? container.decodeIfPresent(AlarmProtocol.Strength.self, forKey: .alarmStrength)) ?? defaults.alarmStrength
        alarmHour = try container.decodeIfPresent(Int.self, forKey: .alarmHour) ?? defaults.alarmHour
        alarmMinute = try container.decodeIfPresent(Int.self, forKey: .alarmMinute) ?? defaults.alarmMinute
        sleepGoal = try container.decodeIfPresent(SleepGoal.self, forKey: .sleepGoal) ?? defaults.sleepGoal
        baselineSleepHours = try container.decodeIfPresent(Double.self, forKey: .baselineSleepHours) ?? defaults.baselineSleepHours
        bandName = try container.decodeIfPresent(String.self, forKey: .bandName) ?? defaults.bandName
        broadcastHeartRate = try container.decodeIfPresent(Bool.self, forKey: .broadcastHeartRate) ?? defaults.broadcastHeartRate
        kitchenEnabled = try container.decodeIfPresent(Bool.self, forKey: .kitchenEnabled) ?? defaults.kitchenEnabled
        dutchNamesEnabled = try container.decodeIfPresent(Bool.self, forKey: .dutchNamesEnabled) ?? defaults.dutchNamesEnabled
        memoryEnabled = try container.decodeIfPresent(Bool.self, forKey: .memoryEnabled) ?? defaults.memoryEnabled
        webLookupEnabled = try container.decodeIfPresent(Bool.self, forKey: .webLookupEnabled) ?? defaults.webLookupEnabled
        vortexStyle = try container.decodeIfPresent(VortexStyle.self, forKey: .vortexStyle) ?? defaults.vortexStyle
        vortexTilt = min(max(try container.decodeIfPresent(Double.self, forKey: .vortexTilt) ?? defaults.vortexTilt,
                             Self.vortexTiltRange.lowerBound), Self.vortexTiltRange.upperBound)
        // Read as plain names, so a metric from a newer version never wipes the list.
        dashboardMetrics = (try? container.decodeIfPresent([String].self, forKey: .dashboardMetrics))
            .map(DashboardMetric.clean) ?? defaults.dashboardMetrics
    }

    /// A band name the user typed, cleaned up. Empty becomes the default.
    public static func cleanBandName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppSettings().bandName : String(trimmed.prefix(24))
    }
}

/// Standard Bluetooth Device Information (service 0x180A).
public enum DeviceInformation {
    public static let characteristics: [String: String] = [
        "2A26": "firmware",
        "2A24": "model",
        "2A25": "serial",
        "2A27": "hardware",
        "2A29": "manufacturer"
    ]

    /// Reads a text characteristic; strips trailing zero bytes and spaces.
    public static func text(_ bytes: [UInt8]) -> String? {
        let trimmed = bytes.reversed().drop(while: { $0 == 0 }).reversed()
        guard let text = String(bytes: Array(trimmed), encoding: .utf8) else { return nil }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? nil : clean
    }

    /// Broadcast heart rate on/off, following the same argument layout as other toggles.
    public static func broadcastFrame(enabled: Bool, sequence: UInt8) -> WhoopFrame {
        .command(.toggleGenericHRProfile, sequence: sequence, arguments: [0x01, enabled ? 0x01 : 0x00, 0x00, 0x00, 0x00])
    }
}
