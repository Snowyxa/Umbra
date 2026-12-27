import Foundation

/// What the pull-down banner, the band dot and the Band page say about syncing.
///
/// Like WHOOP: the band's data comes in by itself, about once an hour (live on Home and Health), so the normal
/// state is green. Orange is only for a real gap: more than `freshWindow` of data still has to come in.
/// Small top-ups happen quietly.
public struct SyncStatus: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        /// Everything up to (almost) now is on the phone.
        case caughtUp
        /// There's a real gap and Umbra is filling it, or getting the connection back to do so.
        case syncing
        /// Synced before, but the band isn't connected now.
        case disconnected
        /// Never synced and not connected.
        case never
    }

    /// The Bluetooth link, as the screens should show it.
    public enum Link: Equatable, Sendable {
        case connected
        /// Just opened, or just dropped out: iOS needs a few seconds to hand the band back.
        /// Not worth showing as "not connected".
        case reconnecting
        case disconnected
    }

    /// The small dot on the band icon, top right.
    public enum Dot: Equatable, Sendable {
        case synced, syncing, disconnected
    }

    /// The cloud next to "Last sync" in Device settings.
    public enum Cloud: Equatable, Sendable {
        /// Green, with a check mark.
        case good
        /// Orange, with an exclamation mark.
        case behind
        /// Red, with a cross.
        case disconnected
    }

    /// A gap this small isn't worth a "Syncing…": it fills itself. A bit more than the time between
    /// two downloads in the background (`BandPower`), so opening Umbra doesn't flash orange.
    public static let freshWindow: TimeInterval = BandPower.backgroundInterval + 5 * 60

    public var state: State
    public var title: String
    public var detail: String

    public var dot: Dot {
        switch state {
        case .caughtUp: return .synced
        case .syncing: return .syncing
        case .disconnected, .never: return .disconnected
        }
    }

    public var cloud: Cloud {
        switch state {
        case .caughtUp: return .good
        case .syncing: return .behind
        case .disconnected, .never: return .disconnected
        }
    }

    /// `lastSync`: up to when the band's data is on the phone.
    /// `bandHasMore`: connected and the band's memory isn't fully downloaded yet.
    public static func make(lastSync: Date?, now: Date, calendar: Calendar, uses24Hour: Bool,
                            link: Link = .disconnected, bandHasMore: Bool = false) -> SyncStatus {
        let isFresh = lastSync.map { now.timeIntervalSince($0) <= freshWindow } ?? false
        let label = lastSyncedLabel(lastSync, now: now, calendar: calendar, uses24Hour: uses24Hour).lowercasedFirstWord
        switch link {
        case .connected where isFresh || (lastSync != nil && !bandHasMore), .reconnecting where isFresh:
            return SyncStatus(state: .caughtUp, title: "Data caught up", detail: "Synced \(label)")
        case .connected:
            return SyncStatus(state: .syncing, title: "Syncing…", detail: "Your band still has data to send")
        case .reconnecting:
            return SyncStatus(state: .syncing, title: "Syncing…", detail: "Connecting to your band")
        case .disconnected:
            guard lastSync != nil else {
                return SyncStatus(state: .never, title: "Not synced yet", detail: "Connect your band to sync")
            }
            return SyncStatus(state: .disconnected, title: "Not connected", detail: "Last synced \(label)")
        }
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

/// How see-through the bar at the bottom is, from not at all to very.
public enum BarGlass: String, Codable, CaseIterable, Sendable {
    case solid, tinted, glass, clear

    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// How the Coach's animal looks in the round button.
public enum CoachButtonStyle: String, Codable, CaseIterable, Sendable {
    /// The face fills the circle.
    case closeUp
    /// The whole animal, sitting in the middle.
    case wholeCat

    public var title: String { self == .closeUp ? "Close-up" : "Whole body" }
}

/// Settings the user changes in the app. Missing keys (from older versions) fall back to defaults,
/// so adding a setting never wipes the others.
public struct AppSettings: Codable, Equatable, Sendable {
    public var showDemoData = true
    public var alarmIsOn = true
    /// How hard the band buzzes for the alarm.
    public var alarmStrength: AlarmProtocol.Strength = .standard
    public var alarmHour = 7
    public var alarmMinute = 0
    public var sleepGoal: SleepGoal = .perform
    public var sleepPlannerStyle: SleepPlannerStyle = .cat
    public var baselineSleepHours = 8.0
    /// The morning check-in on Home. Off hides it; your answers stay.
    public var checkInEnabled = true
    /// What the check-in asks about the day before.
    public var journalHabits: [Habit] = Habit.defaults
    /// The cycle card in Health. An extra: off until you switch it on. Off hides it; your dates stay.
    public var cycleEnabled = false
    public var bandName = "My band"
    public var broadcastHeartRate = false
    /// The Kitchen tab (your recipes). Off hides it; saved recipes stay.
    public var kitchenEnabled = true
    /// The shopping list in Kitchen. An extra: off until you switch it on. Off hides it; the list stays.
    public var shoppingEnabled = false
    /// The EN | NL button on recipes, for Dutch shop names of ingredients. An extra: off until you switch it on.
    public var dutchNamesEnabled = false
    /// The Injuries page in Training, and everything that trains around a logged injury. An extra: off until you
    /// switch it on. Off pauses it; the injury log stays.
    public var injuriesEnabled = false
    /// The guided physio-style check for a sore spot. Off until you switch it on.
    public var bodyChecksEnabled = false
    /// The shoe advice in Training.
    public var shoeGuideEnabled = false
    /// Ready-made workouts you put next to your gym days, in the order you added them.
    public var pinnedWorkouts: [String] = []
    /// The Companion remembers things you tell it (goals, schedule, injuries). Off: nothing new is saved or used.
    public var memoryEnabled = true
    /// The Coach may look things up on Wikipedia (only the search words are sent).
    public var webLookupEnabled = true
    /// Which animal the Coach is, everywhere in the app.
    public var coachAnimal: CoachAnimal = .ice
    /// The animal in the Coach button.
    public var coachButtonStyle: CoachButtonStyle = .closeUp
    /// What's behind the animal in the Coach button.
    public var coachBackdrop: CoachBackdrop = .own
    public var barGlass: BarGlass = .glass
    /// The bar slides away while you scroll down. Off: it always stays.
    public var barHidesOnScroll = false
    /// The colours of the whole app.
    public var theme: AppTheme = .umbra
    /// Themes you made, and which one is on (nil = `theme`). Read them through `look`.
    public var customThemes: [CustomTheme] = []
    public var customThemeID: String?
    /// The shape the dots flow in on the Health page.
    public var vortexStyle: VortexStyle = .galaxy
    /// How far the Health animation slopes towards you, in degrees (0 = seen from straight above).
    public var vortexTilt: Double = 60
    public static let vortexTiltRange: ClosedRange<Double> = 40...80
    /// The lines on Home's "My Dashboard", in order. Customize adds and removes them.
    public var dashboardMetrics: [DashboardMetric] = DashboardMetric.defaults
    /// The notifications that are switched on.
    public var notices: Set<Notice> = Notice.defaults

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
        sleepPlannerStyle = (try? container.decodeIfPresent(SleepPlannerStyle.self, forKey: .sleepPlannerStyle)) ?? defaults.sleepPlannerStyle
        baselineSleepHours = try container.decodeIfPresent(Double.self, forKey: .baselineSleepHours) ?? defaults.baselineSleepHours
        checkInEnabled = try container.decodeIfPresent(Bool.self, forKey: .checkInEnabled) ?? defaults.checkInEnabled
        journalHabits = (try? container.decodeIfPresent([String].self, forKey: .journalHabits))
            .map { $0.compactMap(Habit.init(rawValue:)) } ?? defaults.journalHabits
        cycleEnabled = try container.decodeIfPresent(Bool.self, forKey: .cycleEnabled) ?? defaults.cycleEnabled
        bandName = try container.decodeIfPresent(String.self, forKey: .bandName) ?? defaults.bandName
        broadcastHeartRate = try container.decodeIfPresent(Bool.self, forKey: .broadcastHeartRate) ?? defaults.broadcastHeartRate
        kitchenEnabled = try container.decodeIfPresent(Bool.self, forKey: .kitchenEnabled) ?? defaults.kitchenEnabled
        shoppingEnabled = try container.decodeIfPresent(Bool.self, forKey: .shoppingEnabled) ?? defaults.shoppingEnabled
        dutchNamesEnabled = try container.decodeIfPresent(Bool.self, forKey: .dutchNamesEnabled) ?? defaults.dutchNamesEnabled
        injuriesEnabled = try container.decodeIfPresent(Bool.self, forKey: .injuriesEnabled) ?? defaults.injuriesEnabled
        bodyChecksEnabled = try container.decodeIfPresent(Bool.self, forKey: .bodyChecksEnabled) ?? defaults.bodyChecksEnabled
        shoeGuideEnabled = try container.decodeIfPresent(Bool.self, forKey: .shoeGuideEnabled) ?? defaults.shoeGuideEnabled
        pinnedWorkouts = try container.decodeIfPresent([String].self, forKey: .pinnedWorkouts) ?? defaults.pinnedWorkouts
        memoryEnabled = try container.decodeIfPresent(Bool.self, forKey: .memoryEnabled) ?? defaults.memoryEnabled
        webLookupEnabled = try container.decodeIfPresent(Bool.self, forKey: .webLookupEnabled) ?? defaults.webLookupEnabled
        barGlass = (try? container.decodeIfPresent(BarGlass.self, forKey: .barGlass)) ?? defaults.barGlass
        barHidesOnScroll = try container.decodeIfPresent(Bool.self, forKey: .barHidesOnScroll) ?? defaults.barHidesOnScroll
        coachAnimal = (try? container.decodeIfPresent(CoachAnimal.self, forKey: .coachAnimal)) ?? defaults.coachAnimal
        coachButtonStyle = (try? container.decodeIfPresent(CoachButtonStyle.self, forKey: .coachButtonStyle)) ?? defaults.coachButtonStyle
        coachBackdrop = (try? container.decodeIfPresent(CoachBackdrop.self, forKey: .coachBackdrop)) ?? defaults.coachBackdrop
        // An unknown theme (from a newer version) becomes the default instead of losing every setting.
        theme = (try? container.decodeIfPresent(AppTheme.self, forKey: .theme)) ?? defaults.theme
        customThemes = (try? container.decodeIfPresent([CustomTheme].self, forKey: .customThemes)) ?? defaults.customThemes
        customThemeID = try? container.decodeIfPresent(String.self, forKey: .customThemeID)
        vortexStyle = (try? container.decodeIfPresent(VortexStyle.self, forKey: .vortexStyle)) ?? defaults.vortexStyle
        vortexTilt = min(max(try container.decodeIfPresent(Double.self, forKey: .vortexTilt) ?? defaults.vortexTilt,
                             Self.vortexTiltRange.lowerBound), Self.vortexTiltRange.upperBound)
        // Read as plain names, so a metric from a newer version never wipes the list.
        dashboardMetrics = (try? container.decodeIfPresent([String].self, forKey: .dashboardMetrics))
            .map(DashboardMetric.clean) ?? defaults.dashboardMetrics
        notices = (try? container.decodeIfPresent([String].self, forKey: .notices))
            .map { Set($0.compactMap(Notice.init(rawValue:))) } ?? defaults.notices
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
