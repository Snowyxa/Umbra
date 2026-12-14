import Foundation
import Observation
import UmbraKit

/// The single source of truth for the screens.
/// All maths lives in UmbraKit (and is tested there); this class only wires it together.
@MainActor
@Observable
final class AppModel {
    let packetLog: PacketLog
    let band: BandManager
    let location: LocationService

    var calendar: Calendar = .current
    private(set) var navigator: DayNavigator
    private var storedProfile: UserProfile
    private var storedSettings: AppSettings
    private var storedTrackedDays: Set<DayKey>

    var profile: UserProfile {
        get { storedProfile }
        set { storedProfile = newValue; save(newValue, key: Keys.profile) }
    }

    var settings: AppSettings {
        get { storedSettings }
        set { storedSettings = newValue; save(newValue, key: Keys.settings) }
    }

    private(set) var trackedDays: Set<DayKey> {
        get { storedTrackedDays }
        set { storedTrackedDays = newValue; save(newValue, key: Keys.trackedDays) }
    }

    private enum Keys {
        static let profile = "umbra.profile"
        static let settings = "umbra.settings"
        static let trackedDays = "umbra.trackedDays"
    }

    init() {
        let log = PacketLog()
        packetLog = log
        band = BandManager(log: log)
        location = LocationService()
        navigator = DayNavigator(today: DayKey(Date(), calendar: .current))
        storedProfile = Self.load(UserProfile.self, key: Keys.profile) ?? UserProfile()
        storedSettings = Self.load(AppSettings.self, key: Keys.settings) ?? AppSettings()
        storedTrackedDays = Self.load(Set<DayKey>.self, key: Keys.trackedDays) ?? []

        band.broadcastOnConnect = storedSettings.broadcastHeartRate
        band.onHeartRate = { [weak self] _, _ in
            self?.markTodayTracked()
        }
    }

    /// UI tests launch with "-UITests": no Bluetooth or location prompts, fixed demo data.
    static var isUITesting: Bool { ProcessInfo.processInfo.arguments.contains("-UITests") }

    /// The startup animation plays on every launch, except in UI tests that do not ask for it.
    static var showsSplash: Bool { !isUITesting || ProcessInfo.processInfo.arguments.contains("-SplashTest") }

    /// How long the finished splash stays before the app appears. Longer in the splash UI test,
    /// because the test runner waits for animations to settle before it looks.
    /// UI tests can't hold a finger on the screen while they look, so this shows the page as if pulled down.
    static var showsPulledBanner: Bool { ProcessInfo.processInfo.arguments.contains("-PulledBanner") }

    static var splashHoldMilliseconds: Int { ProcessInfo.processInfo.arguments.contains("-SplashTest") ? 8000 : 1000 }

    func start() {
        refreshToday()
        guard !Self.isUITesting else { return }
        band.start()
        location.refresh()
        refreshToday()
    }

    // MARK: - Days

    var today: DayKey { navigator.today }
    var selectedDay: DayKey { navigator.selected }

    func refreshToday() {
        navigator.updateToday(DayKey(Date(), calendar: calendar))
    }

    func goBack() { navigator.goBack(calendar: calendar) }
    func goForward() { navigator.goForward(calendar: calendar) }
    func select(_ day: DayKey) { navigator.select(day) }

    func dayTitle() -> String {
        navigator.title(calendar: calendar, locale: .current)
    }

    /// Real data is stored from Phase 2 on. Until then, demo days fill the screen.
    func summary(for day: DayKey) -> DaySummary? {
        guard day <= today else { return nil }
        return settings.showDemoData ? DemoData.summary(for: day, calendar: calendar) : nil
    }

    var dashboard: DashboardState {
        DashboardState.make(from: summary(for: selectedDay), locale: .current)
    }

    var selectedSummary: DaySummary? { summary(for: selectedDay) }

    // MARK: - Sync

    var syncStatus: SyncStatus {
        SyncStatus.make(lastSync: band.status.lastSync, now: Date(), calendar: calendar, uses24Hour: Self.uses24HourClock)
    }

    var lastSyncedLabel: String {
        SyncStatus.lastSyncedLabel(band.status.lastSync, now: Date(), calendar: calendar, uses24Hour: Self.uses24HourClock)
    }

    func syncNow() async {
        await band.syncNow()
    }

    func setBroadcastHeartRate(_ enabled: Bool) {
        settings.broadcastHeartRate = enabled
        band.setBroadcastHeartRate(enabled)
    }

    // MARK: - Streak

    var currentStreak: Int {
        Streak.current(trackedDays: trackedDays, today: today, calendar: calendar)
    }

    var longestStreak: Int {
        Streak.longest(trackedDays: trackedDays, calendar: calendar)
    }

    private func markTodayTracked() {
        let day = DayKey(Date(), calendar: calendar)
        if !trackedDays.contains(day) {
            trackedDays.insert(day)
        }
    }

    // MARK: - Tonight's sleep

    /// The next time the alarm will go off, from now.
    var nextAlarm: Date {
        let now = Date()
        let parts = DateComponents(hour: settings.alarmHour, minute: settings.alarmMinute)
        return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? now
    }

    var sleepCard: SleepCardState {
        var sundown: Date?
        if let coordinate = location.coordinate {
            sundown = SolarCalculator.sunset(
                on: Date(),
                latitude: coordinate.latitude,
                longitude: coordinate.longitude,
                timeZone: calendar.timeZone
            )
        }
        let need = SleepPlanner.sleepNeed(.init(
            baselineHours: settings.baselineSleepHours,
            dayStrain: summary(for: today)?.dayStrain ?? 0,
            typicalStrain: 10
        ))
        return SleepCardState.make(
            sundown: sundown,
            alarm: nextAlarm,
            alarmIsOn: settings.alarmIsOn,
            needHours: need,
            goal: settings.sleepGoal,
            timeZone: calendar.timeZone,
            uses24Hour: Self.uses24HourClock
        )
    }

    /// Saves the alarm and programs it on the band when connected.
    func applyAlarmToBand() {
        guard band.status.connection == .connected else { return }
        if settings.alarmIsOn {
            let wake = nextAlarm
            band.send { AlarmProtocol.setFrame(wakeAt: wake, sequence: $0) }
        } else {
            band.send { AlarmProtocol.clearFrame(sequence: $0) }
        }
    }

    static var uses24HourClock: Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? ""
        return !format.contains("a")
    }

    // MARK: - Saving

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
