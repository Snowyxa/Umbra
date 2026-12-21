import Foundation

/// One day in one small file: what the band measured per minute, and what Umbra made of it.
/// Made to be sent to Claude, to check the numbers against the raw signal and tune them.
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
    }

    public var format = 1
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
                          temp: Statistics.mean(samples.compactMap(\.skinTemperature)).map { rounded($0, 2) })
        }
        let withHeart = minutes.filter { $0.bpm != nil }.count
        return DayPacket(day: day.description, timeZone: calendar.timeZone.identifier, appVersion: appVersion, firmware: firmware,
                         coveragePercent: min(100, Int((Double(withHeart) / 1440 * 100).rounded())),
                         profile: anonymous, summary: summary, minutes: minutes)
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    /// RMSSD of one minute of beat gaps. Skips impossible gaps and jumps over 20 % (missed or extra beats).
    static func rmssd(_ gaps: [Int]) -> Double? {
        var squares: [Double] = []
        for (a, b) in zip(gaps, gaps.dropFirst()) {
            guard (300...2000).contains(a), (300...2000).contains(b), Double(abs(b - a)) <= 0.2 * Double(a) else { continue }
            squares.append(Double((b - a) * (b - a)))
        }
        guard squares.count >= 20, let mean = Statistics.mean(squares) else { return nil }
        return mean.squareRoot()
    }

    private static func rounded(_ value: Double, _ digits: Int) -> Double {
        let factor = pow(10, Double(digits))
        return (value * factor).rounded() / factor
    }
}
