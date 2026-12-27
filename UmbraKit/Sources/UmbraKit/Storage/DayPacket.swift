import Foundation

/// One day in one small file: what the band measured per minute, and what Umbra made of it.
/// Made to check the numbers against the raw signal and tune them.
public struct DayPacket: Codable, Equatable, Sendable {
    public struct Minute: Codable, Equatable, Sendable {
        /// Minutes after midnight.
        public var m: Int
        public var bpm: Double?
        /// Beat-to-beat variability (RMSSD, ms) of this minute, when there were enough clean gaps.
        public var rmssd: Double?
        /// Average movement, in g.
        public var motion: Double?
        /// Skin temperature, °C.
        public var temp: Double?
        /// Lying still according to the arm angle (what sleep detection uses).
        public var still: Bool?
        /// Breaths a minute, worked out every 10 minutes.
        public var breaths: Double?

        public init(m: Int, bpm: Double? = nil, rmssd: Double? = nil, motion: Double? = nil, temp: Double? = nil,
                    still: Bool? = nil, breaths: Double? = nil) {
            self.m = m
            self.bpm = bpm
            self.rmssd = rmssd
            self.motion = motion
            self.temp = temp
            self.still = still
            self.breaths = breaths
        }
    }

    public var format = 2
    public var day: String
    public var timeZone: String
    public var appVersion: String
    public var firmware: String?
    /// Share of the day with heart rate, 0–100.
    public var coveragePercent: Int
    public var profile: UserProfile
    public var summary: DaySummary?
    public var minutes: [Minute]

    public static func make(day: DayKey, calendar: Calendar, readings: [HeartReading], body: [BodySample], summary: DaySummary?,
                            profile: UserProfile, appVersion: String, firmware: String?) -> DayPacket {
        let start = day.startDate(in: calendar)
        func minute(_ time: Date) -> Int { Int((time.timeIntervalSince(start) / 60).rounded(.down)) }
        let heart = Dictionary(grouping: readings.filter { $0.bpm > 0 }) { minute($0.time) }
        let moves = Dictionary(grouping: body) { minute($0.time) }
        let keys = Set(heart.keys).union(moves.keys).filter { (0..<(25 * 60)).contains($0) }.sorted()
        let still = MotionSleep.stillMinutes(body)
        // Your name isn't needed to check numbers.
        var anonymous = profile
        anonymous.name = ""
        let minutes = keys.map { key -> Minute in
            let beats = (heart[key] ?? []).sorted { $0.time < $1.time }
            let samples = moves[key] ?? []
            return Minute(m: key,
                          bpm: Statistics.mean(beats.map { Double($0.bpm) }).map { rounded($0, 1) },
                          rmssd: rmssd(beats.flatMap(\.rrMs)).map { rounded($0, 1) },
                          motion: Statistics.mean(samples.map(\.motion)).map { rounded($0, 3) },
                          temp: Statistics.mean(samples.compactMap(\.skinTemperature)).map { rounded($0, 2) },
                          still: still[Int(start.timeIntervalSince1970) + key * 60],
                          breaths: key % 10 == 0 ? breaths(heart, from: key) : nil)
        }
        let withHeart = minutes.filter { $0.bpm != nil }.count
        return DayPacket(day: day.description, timeZone: calendar.timeZone.identifier, appVersion: appVersion, firmware: firmware,
                         coveragePercent: min(100, Int((Double(withHeart) / 1440 * 100).rounded())),
                         profile: anonymous, summary: summary, minutes: minutes)
    }

    public func encoded() throws -> Data { try Self.encode(self) }

    static func encode(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    /// Leaves out the minutes before `time`. The day's summary stays: it's about the whole day.
    public func since(_ time: Date, day: DayKey, calendar: Calendar) -> DayPacket {
        let start = day.startDate(in: calendar)
        var copy = self
        copy.minutes = minutes.filter { start.addingTimeInterval(Double($0.m) * 60) >= time }
        return copy
    }

    /// RMSSD of one minute of beat gaps. Skips impossible gaps and jumps over 20 % (missed or extra beats).
    static func rmssd(_ gaps: [Int]) -> Double? {
        HeartRateVariability.pairedRMSSD(gaps)
    }

    /// Breathing rate of the two minutes from `minute`.
    private static func breaths(_ heart: [Int: [HeartReading]], from minute: Int) -> Double? {
        let beats = ((heart[minute] ?? []) + (heart[minute + 1] ?? [])).sorted { $0.time < $1.time }
        return Breathing.windowRate(HeartRateVariability.clean(beats.flatMap(\.rrMs).map(Double.init))).map { rounded($0, 1) }
    }

    private static func rounded(_ value: Double, _ digits: Int) -> Double {
        let factor = pow(10, Double(digits))
        return (value * factor).rounded() / factor
    }
}

/// Several days in one file, oldest first: the last 24 hours or the last week.
public struct DayPacketBundle: Codable, Equatable, Sendable {
    public var format = 1
    public var from: Date
    public var to: Date
    public var days: [DayPacket]
    /// The band's battery per day, as the lines of a table (`BatteryLog`).
    public var battery: [String]?
    /// What Umbra asked of the phone per day, in the same way (`PhoneLog`).
    public var phone: [String]?

    public init(from: Date, to: Date, days: [DayPacket], battery: [String]? = nil, phone: [String]? = nil) {
        self.from = from
        self.to = to
        self.days = days
        self.battery = battery
        self.phone = phone
    }

    public func encoded() throws -> Data { try DayPacket.encode(self) }
}
