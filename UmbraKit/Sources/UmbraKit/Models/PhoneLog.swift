import Foundation

/// What Umbra asked of the phone each day: processor, memory, Bluetooth and the Coach's AI. It fills itself and goes
/// along with the files you share, like `BatteryLog`, so a phone that feels slow can be explained afterwards.
///
/// The app hands over the running totals of its process. This works out what was added since the last time.
public struct PhoneLog: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        /// The Umbra version of that day (the last one, on the day of an update).
        public var version = ""
        /// Seconds Umbra was on screen.
        public var open: TimeInterval = 0
        /// Seconds of processor time, on screen and in the background.
        public var workOpen: TimeInterval = 0
        public var workClosed: TimeInterval = 0
        /// The most memory seen, in MB. On screen that includes the Coach's AI.
        public var memoryOpen = 0.0
        public var memoryClosed = 0.0
        /// Bytes that came from the band.
        public var bytes = 0
        public var downloads = 0
        /// Seconds the band was sending its memory.
        public var downloading: TimeInterval = 0
        /// Downloads that started while you listened to something.
        public var whileListening = 0
        /// Seconds the Coach's AI was in memory.
        public var ai: TimeInterval = 0
    }

    /// Running totals since Umbra started.
    public struct Totals: Equatable, Sendable {
        public var work: TimeInterval
        public var bytes: Int
        /// Right now, in MB.
        public var memory: Double

        public init(work: TimeInterval, bytes: Int, memory: Double) {
            self.work = work
            self.bytes = bytes
            self.memory = memory
        }
    }

    static let keepDays = 90

    public private(set) var days: [String: Day] = [:]
    private var version = ""
    // Only true for this run of the app: after a restart the totals start at zero again.
    private var last: Last?
    private struct Last: Equatable, Sendable {
        var time: Date
        var totals: Totals
        var isOpen: Bool
        var aiIsAwake: Bool
    }

    private enum CodingKeys: String, CodingKey { case days, version }

    public init() {}

    public mutating func launched(version: String) {
        self.version = version
        last = nil
    }

    /// Call when Umbra opens or closes, when the AI wakes up or goes, and now and then in between.
    /// Everything since the last call is counted under how it was then.
    public mutating func measure(_ totals: Totals, isOpen: Bool, aiIsAwake: Bool, at now: Date, calendar: Calendar) {
        let before = last
        last = Last(time: now, totals: totals, isOpen: isOpen, aiIsAwake: aiIsAwake)
        let wasOpen = before?.isOpen ?? isOpen
        // Before the first call: what starting up took.
        let work = max(0, totals.work - (before?.totals.work ?? 0)), bytes = max(0, totals.bytes - (before?.totals.bytes ?? 0))
        let passed = before.map { max(0, now.timeIntervalSince($0.time)) } ?? 0
        change(now, calendar) { day in
            if wasOpen { day.workOpen += work } else { day.workClosed += work }
            day.bytes += bytes
            if isOpen {
                day.memoryOpen = max(day.memoryOpen, totals.memory)
            } else if before?.isOpen == false, before?.aiIsAwake == false {
                // Not at the moment of closing: that memory was for the screen, or for the AI that is just leaving.
                day.memoryClosed = max(day.memoryClosed, totals.memory)
            }
            // Nobody keeps Umbra on screen for half a day: then the phone's clock was changed.
            guard passed < 12 * 3600 else { return }
            if wasOpen { day.open += passed }
            if before?.aiIsAwake == true { day.ai += passed }
        }
    }

    public mutating func downloaded(seconds: TimeInterval, whileListening: Bool, at now: Date, calendar: Calendar) {
        change(now, calendar) { day in
            day.downloads += 1
            day.downloading += max(0, seconds)
            if whileListening { day.whileListening += 1 }
        }
    }

    // MARK: - What it says

    /// A normal day, from the last 7 days that were measured.
    public struct Week: Equatable, Sendable {
        public var open: TimeInterval = 0
        public var workClosed: TimeInterval = 0
        public var memoryClosed = 0.0
        public var downloads = 0.0
        public var downloading: TimeInterval = 0
        public var ai: TimeInterval = 0
    }

    /// Nil without a single day.
    public func week(endingOn last: DayKey, calendar: Calendar) -> Week? {
        let found = (0..<7).compactMap { days[last.adding(days: -$0, calendar: calendar).description] }
        guard !found.isEmpty else { return nil }
        func average(_ value: (Day) -> Double) -> Double { found.reduce(0) { $0 + value($1) } / Double(found.count) }
        return Week(open: average(\.open), workClosed: average(\.workClosed), memoryClosed: found.map(\.memoryClosed).max() ?? 0,
                    downloads: average { Double($0.downloads) }, downloading: average(\.downloading), ai: average(\.ai))
    }

    static let header = "day,app,open_minutes,processor_open_seconds,processor_background_seconds,memory_open_mb,memory_background_mb,"
        + "bluetooth_mb,downloads,download_seconds,downloads_while_listening,coach_ai_minutes"

    /// One line per day, oldest first, with a header.
    public var csvLines: [String] {
        [Self.header] + days.sorted { $0.key < $1.key }.map { key, day in
            [key, day.version, Self.text(day.open / 60), Self.text(day.workOpen), Self.text(day.workClosed), Self.text(day.memoryOpen),
             Self.text(day.memoryClosed), Self.text(Double(day.bytes) / 1_000_000), "\(day.downloads)", Self.text(day.downloading),
             "\(day.whileListening)", Self.text(day.ai / 60)].joined(separator: ",")
        }
    }

    public var csv: String { csvLines.joined(separator: "\n") + "\n" }

    // MARK: - Private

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
