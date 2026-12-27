import Foundation

/// What happened to the band's battery each day, and what was asked of the band. It fills itself and goes along
/// with the files you share, so a battery that goes down fast can be explained afterwards.
///
/// Time and battery drop between two readings are spread over the days in between, so a band that was away
/// for a weekend doesn't get one terrible Monday.
public struct BatteryLog: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        /// The Umbra version of that day (the last one, on the day of an update).
        public var version = ""
        /// Percent the battery went down.
        public var drop = 0.0
        /// Time between battery readings, without charging: what `drop` was measured over.
        public var measured: TimeInterval = 0
        public var live: TimeInterval = 0
        public var broadcast: TimeInterval = 0
        public var downloads = 0
        public var connections = 0
        public var wasCharged = false

        /// Percent per 24 hours. Nil with less than 6 hours measured.
        public var dropPerDay: Double? { measured >= 6 * 3600 ? drop / measured * 86_400 : nil }
    }

    static let keepDays = 90

    public private(set) var days: [String: Day] = [:]
    private var version = ""
    private var lastPercent: Double?
    private var lastReading: Date?
    private var liveSince: Date?
    private var broadcastSince: Date?

    public init() {}

    // MARK: - What happens

    /// Umbra starts. When it stopped nobody knows, so a stream that was still on isn't counted any further.
    /// The broadcast is: the band keeps that up by itself.
    public mutating func launched(version: String) {
        self.version = version
        liveSince = nil
    }

    public mutating func battery(percent: Double, isCharging: Bool, at now: Date, calendar: Calendar) {
        settle(now, calendar)
        guard !isCharging else {
            change(now, calendar) { $0.wasCharged = true }
            (lastPercent, lastReading) = (nil, nil)
            return
        }
        guard let last = lastPercent, let since = lastReading, since <= now else {
            (lastPercent, lastReading) = (percent, now)
            return
        }
        // Charged while Umbra wasn't connected: what went down before that is unknown. One percent up is only rounding.
        guard percent <= last + 1 else {
            change(now, calendar) { $0.wasCharged = true }
            (lastPercent, lastReading) = (percent, now)
            return
        }
        let drop = max(0, last - percent), total = now.timeIntervalSince(since)
        spread(since, now, calendar) { day, seconds in
            day.measured += seconds
            if total > 0 { day.drop += drop * seconds / total }
        }
        (lastPercent, lastReading) = (min(last, percent), now)
    }

    public mutating func live(_ isOn: Bool, at now: Date, calendar: Calendar) {
        settle(now, calendar)
        liveSince = isOn ? now : nil
    }

    public mutating func broadcast(_ isOn: Bool, at now: Date, calendar: Calendar) {
        settle(now, calendar)
        broadcastSince = isOn ? now : nil
    }

    public mutating func downloaded(at now: Date, calendar: Calendar) { change(now, calendar) { $0.downloads += 1 } }

    public mutating func connected(at now: Date, calendar: Calendar) { change(now, calendar) { $0.connections += 1 } }

    /// Another band: its battery has nothing to do with the last reading.
    public mutating func forgetBand() {
        (lastPercent, lastReading, liveSince, broadcastSince) = (nil, nil, nil, nil)
    }

    // MARK: - What it says

    /// How long a full charge lasts, over every day in the log. `BatteryPace` only knows the charge you're on now.
    public struct Average: Equatable, Sendable {
        /// Days from full to empty.
        public var days: Double
        /// How much was measured, in days.
        public var measuredDays: Double
    }

    /// Nil until enough was measured: 12 hours, and 3 percent down.
    public var average: Average? {
        let measured = days.values.reduce(0) { $0 + $1.measured }, drop = days.values.reduce(0) { $0 + $1.drop }
        guard measured >= BatteryPace.minimumTime, drop >= BatteryPace.minimumDrop else { return nil }
        return Average(days: measured / 86_400 * 100 / drop, measuredDays: measured / 86_400)
    }

    /// Percent per 24 hours for the last days that were measured long enough, oldest first.
    public func dropPerDay(last count: Int) -> [DayDrop] {
        days.compactMap { key, day in day.dropPerDay.map { DayDrop(day: key, percent: $0) } }.sorted { $0.day < $1.day }.suffix(count)
    }

    public struct DayDrop: Equatable, Sendable, Identifiable {
        /// "2026-12-27"
        public var day: String
        public var percent: Double
        public var id: String { day }
    }

    static let header = "day,app,drop_percent,hours_measured,percent_per_day,live_hours,broadcast_hours,downloads,connections,charged"

    /// One line per day, oldest first, with a header.
    public var csvLines: [String] {
        [Self.header] + days.sorted { $0.key < $1.key }.map { key, day in
            [key, day.version, Self.text(day.drop), Self.text(day.measured / 3600), day.dropPerDay.map(Self.text) ?? "",
             Self.text(day.live / 3600), Self.text(day.broadcast / 3600), "\(day.downloads)", "\(day.connections)",
             day.wasCharged ? "yes" : "no"].joined(separator: ",")
        }
    }

    public var csv: String { csvLines.joined(separator: "\n") + "\n" }

    // MARK: - Private

    /// Counts what's on up to now, so a crash never costs more than the time since the last reading.
    private mutating func settle(_ now: Date, _ calendar: Calendar) {
        if let since = liveSince {
            spread(since, now, calendar) { $0.live += $1 }
            liveSince = now
        }
        if let since = broadcastSince {
            spread(since, now, calendar) { $0.broadcast += $1 }
            broadcastSince = now
        }
    }

    /// Cuts a stretch of time at every midnight.
    private mutating func spread(_ start: Date, _ end: Date, _ calendar: Calendar, _ add: (inout Day, TimeInterval) -> Void) {
        // Longer than the log goes back (or a clock that was set wrong) can't be told apart from nonsense.
        guard end > start, end.timeIntervalSince(start) < Double(Self.keepDays) * 86_400 else { return }
        var from = start
        while from < end {
            let midnight = calendar.dateInterval(of: .day, for: from)?.end ?? end
            let to = midnight > from ? min(midnight, end) : end
            change(from, calendar) { add(&$0, to.timeIntervalSince(from)) }
            from = to
        }
    }

    private mutating func change(_ time: Date, _ calendar: Calendar, _ change: (inout Day) -> Void) {
        let key = DayKey(time, calendar: calendar).description
        var day = days[key] ?? Day()
        if !version.isEmpty { day.version = version }
        change(&day)
        days[key] = day
        if days.count > Self.keepDays, let oldest = days.keys.min() { days[oldest] = nil }
    }

    /// One digit after the point, the same on every phone.
    private static func text(_ value: Double) -> String { "\((value * 10).rounded() / 10)" }
}
