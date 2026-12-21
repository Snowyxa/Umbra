import Foundation

/// The few notifications Umbra may send. Modelled on WHOOP's, minus the chatty ones:
/// each can be switched off, and none repeats itself.
public enum Notice: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Umbra was swiped away, or no data came in for hours.
    case umbraClosed
    /// The band is at 20 %, and once more at 10 %.
    case batteryLow
    /// Recovery and sleep are ready, once each morning.
    case morning
    /// Several night values are far from your normal at the same time.
    case healthAlert
    /// Half an hour before tonight's bedtime.
    case bedtime

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .umbraClosed: return "Umbra closed"
        case .batteryLow: return "Band battery low"
        case .morning: return "Recovery ready"
        case .healthAlert: return "Unusual night"
        case .bedtime: return "Bedtime reminder"
        }
    }

    public var detail: String {
        switch self {
        case .umbraClosed: return "When you swipe Umbra away, or when no data came in for 3 hours."
        case .batteryLow: return "At 20% and once more at 10%."
        case .morning: return "Once a morning, when your night has been worked out."
        case .healthAlert: return "Only when at least two night values are far from your normal."
        case .bedtime: return "30 minutes before the bedtime in your sleep planner."
        }
    }

    /// On for a new user. The bedtime reminder is a choice, not a default.
    public static let defaults: Set<Notice> = [.umbraClosed, .batteryLow, .morning, .healthAlert]

    public struct Message: Equatable, Sendable {
        public var title: String
        public var body: String

        public init(title: String, body: String) {
            self.title = title
            self.body = body
        }
    }
}

/// Decides when a notification is worth sending. No clocks or phone code in here, so it's all tested.
public enum NoticeRules {
    // MARK: Battery

    public static let batterySteps: [Int] = [10, 20]

    /// `warned`: the lowest step already warned about since the last charge (nil = none).
    /// Returns the step to warn about now (or nil), and what to remember.
    public static func battery(percent: Double, isCharging: Bool, warned: Int?) -> (warn: Int?, warned: Int?) {
        if isCharging || percent >= 30 { return (nil, nil) }
        guard let step = batterySteps.first(where: { percent <= Double($0) }) else { return (nil, warned) }
        if let warned, warned <= step { return (nil, warned) }
        return (step, step)
    }

    public static func batteryMessage(percent: Double) -> Notice.Message {
        let shown = Int(percent.rounded())
        return .init(title: "Band battery \(shown)%",
                     body: shown <= 10 ? "Charge it now, or tonight's sleep won't be recorded." : "Charge it before bed so your night is recorded.")
    }

    // MARK: Closed

    public static let closed = Notice.Message(
        title: "Umbra is closed",
        body: "Your band keeps recording, but nothing syncs. Open Umbra and leave it in the background."
    )

    public static let silent = Notice.Message(
        title: "No band data for 3 hours",
        body: "Open Umbra to catch up."
    )

    /// How long without data before `silent` goes out.
    public static let silentAfter: TimeInterval = 3 * 3600

    // MARK: Morning

    /// How long after waking the night counts as finished, and when it's too late to still be news.
    static let morningWindow: ClosedRange<TimeInterval> = (15 * 60)...(5 * 3600)

    /// The one notification of the morning, or nil when there's nothing (yet).
    /// An unusual night replaces the normal message, so there are never two.
    public static func morning(today: DaySummary, history: [DaySummary], now: Date, enabled: Set<Notice>) -> Notice.Message? {
        guard !today.isDemo, let sleep = today.sleep,
              morningWindow.contains(now.timeIntervalSince(sleep.wakeTime)) else { return nil }
        if enabled.contains(.healthAlert) {
            let signals = unusualSignals(today: today, history: history)
            if signals.count >= 2 {
                return .init(title: "Unusual night",
                             body: signals.joined(separator: ", ") + ". Take it easy today and see how you feel.")
            }
        }
        guard enabled.contains(.morning), let recovery = today.recovery else { return nil }
        var body = today.sleepHours.map { "You slept \(Format.hoursMinutes($0))." } ?? ""
        switch RecoveryZone(score: recovery) {
        case .green: body += " Ready for a hard session."
        case .yellow: body += " A normal day fits."
        case .red: body += " Keep today light."
        }
        return .init(title: "Recovery \(Format.percent(recovery))", body: body.trimmingCharacters(in: .whitespaces))
    }

    /// Night values far on the worrying side of your last 30 nights (needs at least 7).
    /// "Far" is 2 normal wobbles and at least a minimum step, so a very steady person isn't alarmed by noise.
    public static func unusualSignals(today: DaySummary, history: [DaySummary]) -> [String] {
        func isFar(_ value: Double?, _ metric: (DaySummary) -> Double?, atLeast: Double, up: Bool) -> Bool {
            guard let value else { return false }
            let past = history.prefix(30).compactMap(metric)
            guard past.count >= 7, let normal = Baseline(values: past) else { return false }
            let step = max(2 * normal.standardDeviation, atLeast)
            return up ? value >= normal.mean + step : value <= normal.mean - step
        }
        var signals: [String] = []
        if isFar(today.restingHeartRate, { $0.restingHeartRate }, atLeast: 5, up: true) { signals.append("Resting heart rate up") }
        if isFar(today.respiratoryRate, { $0.respiratoryRate }, atLeast: 1, up: true) { signals.append("Breathing faster") }
        if isFar(today.skinTemperature, { $0.skinTemperature }, atLeast: 0.7, up: true) { signals.append("Skin warmer") }
        if isFar(today.hrv, { $0.hrv }, atLeast: 10, up: false) { signals.append("HRV down") }
        return signals
    }

    // MARK: Bedtime

    /// When the reminder goes out: 30 minutes before bedtime, or nil when that has passed.
    public static func bedtimeReminder(bedtime: Date, now: Date) -> Date? {
        let at = bedtime.addingTimeInterval(-30 * 60)
        return at > now ? at : nil
    }
}
