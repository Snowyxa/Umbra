import Foundation

/// One heart-rate reading from the band, with the beat-to-beat gaps that came with it (if any).
public struct HeartReading: Equatable, Sendable {
    public var time: Date
    public var bpm: Int
    /// Gaps between heartbeats, in milliseconds. Empty when the band didn't send them.
    public var rrMs: [Int]

    public init(time: Date, bpm: Int, rrMs: [Int] = []) {
        self.time = time
        self.bpm = bpm
        self.rrMs = rrMs
    }
}

/// A compact file format for heart samples, so a day of one-per-second readings stays small (~0.4 MB).
///
/// Each record: 4 bytes time (whole seconds since 2001, little-endian), 1 byte bpm,
/// 1 byte number of gaps (up to 8), then 2 bytes per gap (ms, little-endian).
/// Records are only ever appended, so a crash can at most cut the last one short.
public enum HeartReadingCodec {
    public static let maxGaps = 8

    public static func encode(_ sample: HeartReading) -> [UInt8] {
        let seconds = UInt32(clamping: Int64(sample.time.timeIntervalSinceReferenceDate.rounded(.down)))
        var bytes: [UInt8] = [
            UInt8(seconds & 0xFF), UInt8((seconds >> 8) & 0xFF), UInt8((seconds >> 16) & 0xFF), UInt8((seconds >> 24) & 0xFF),
            UInt8(clamping: sample.bpm)
        ]
        let gaps = sample.rrMs.prefix(maxGaps)
        bytes.append(UInt8(gaps.count))
        for gap in gaps {
            let value = UInt16(clamping: gap)
            bytes.append(UInt8(value & 0xFF))
            bytes.append(UInt8(value >> 8))
        }
        return bytes
    }

    public static func encode(_ samples: [HeartReading]) -> [UInt8] {
        samples.flatMap(encode)
    }

    /// Reads every complete record; a cut-off record at the end is ignored.
    public static func decode(_ bytes: [UInt8]) -> [HeartReading] {
        var samples: [HeartReading] = []
        samples.reserveCapacity(bytes.count / 6)
        var index = 0
        while index + 6 <= bytes.count {
            let seconds = UInt32(bytes[index]) | UInt32(bytes[index + 1]) << 8 | UInt32(bytes[index + 2]) << 16 | UInt32(bytes[index + 3]) << 24
            let bpm = Int(bytes[index + 4])
            let count = Int(bytes[index + 5])
            let end = index + 6 + count * 2
            guard count <= maxGaps, end <= bytes.count else { break }
            var gaps: [Int] = []
            gaps.reserveCapacity(count)
            var at = index + 6
            while at < end {
                gaps.append(Int(UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8))
                at += 2
            }
            samples.append(HeartReading(time: Date(timeIntervalSinceReferenceDate: TimeInterval(seconds)), bpm: bpm, rrMs: gaps))
            index = end
        }
        return samples
    }
}

/// Live readings and downloaded history can cover the same seconds. Keeps one reading per second.
public enum HeartReadingMerge {
    /// Sorted by time, one reading per whole second. When two share a second,
    /// the one with more beat gaps wins (better for HRV); on a tie, the first one stays.
    public static func deduplicated(_ readings: [HeartReading]) -> [HeartReading] {
        // Almost always the case, and much faster than sorting a whole day.
        if zip(readings, readings.dropFirst()).allSatisfy({ second($0.time) < second($1.time) }) { return readings }
        let sorted = readings.enumerated().sorted {
            let a = second($0.element.time), b = second($1.element.time)
            return a != b ? a < b : $0.offset < $1.offset
        }.map(\.element)
        var result: [HeartReading] = []
        result.reserveCapacity(sorted.count)
        for reading in sorted {
            if let last = result.last, second(last.time) == second(reading.time) {
                if reading.rrMs.count > last.rrMs.count { result[result.count - 1] = reading }
            } else {
                result.append(reading)
            }
        }
        return result
    }

    private static func second(_ date: Date) -> Int64 {
        Int64(date.timeIntervalSinceReferenceDate.rounded(.down))
    }
}

/// Average heart rate for one minute.
public struct MinuteHeartRate: Equatable, Sendable {
    /// Start of the minute.
    public var time: Date
    public var bpm: Double
    /// From the band's motion sensor: lying still (sustained inactivity), moving, or nil when unknown.
    public var still: Bool?

    public init(time: Date, bpm: Double, still: Bool? = nil) {
        self.time = time
        self.bpm = bpm
        self.still = still
    }

    /// Adds the motion sensor's verdict to each minute (van Hees sustained inactivity, see `MotionSleep`).
    public static func withMotion(_ minutes: [MinuteHeartRate], body: [BodySample]) -> [MinuteHeartRate] {
        guard !body.isEmpty else { return minutes }
        let still = MotionSleep.stillMinutes(body)
        return minutes.map { minute in
            var copy = minute
            copy.still = still[Int(minute.time.timeIntervalSince1970 / 60) * 60]
            return copy
        }
    }

    /// Averages readings per minute. Zero readings (band off the wrist) are skipped.
    public static func from(_ samples: [HeartReading]) -> [MinuteHeartRate] {
        var sums: [Int: (Double, Int)] = [:]
        for sample in samples where sample.bpm > 25 {
            let minute = Int((sample.time.timeIntervalSinceReferenceDate / 60).rounded(.down))
            let current = sums[minute] ?? (0, 0)
            sums[minute] = (current.0 + Double(sample.bpm), current.1 + 1)
        }
        return sums.keys.sorted().map { minute in
            let (sum, count) = sums[minute]!
            return MinuteHeartRate(time: Date(timeIntervalSinceReferenceDate: TimeInterval(minute * 60)), bpm: sum / Double(count))
        }
    }
}
