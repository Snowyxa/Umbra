import Foundation

/// Every byte the band sends (and every command Umbra sends it), kept forever in day files.
///
/// Why: today Umbra only understands part of what the band sends (heart rate, beat gaps, battery).
/// Keeping the raw bytes means a later version that learns to read more (motion, temperature,
/// SpO₂, new record types) can go back over all your old days, without starting tracking again.
///
/// File layout: an 8-byte header `UMBRAW1\n`, then records, each:
///   `A5` | time (u64 LE, ms since 1970) | channel (u8) | length (u16 LE) | bytes
/// Records are appended as they arrive, so a file cut off mid-record (app killed) still reads
/// up to the last whole record.
public enum RawArchive {
    public static let header: [UInt8] = Array("UMBRAW1\n".utf8)
    static let marker: UInt8 = 0xA5
    static let recordOverhead = 12

    /// Where a packet came from. Numbers are stored in the files, so never change them.
    public enum Channel: UInt8, Sendable, CaseIterable {
        /// A command Umbra wrote to the band.
        case sent = 0
        case commandFromStrap = 1
        case events = 2
        case data = 3
        case standardHeartRate = 4
        case battery = 5
        case memfault = 6
        case deviceInformation = 7
        case other = 255

        /// The channel for a characteristic UUID (any case, short or long form).
        public static func forCharacteristic(_ uuid: String) -> Channel {
            switch uuid.uppercased() {
            case WhoopUUID.commandFromStrap: return .commandFromStrap
            case WhoopUUID.eventsFromStrap: return .events
            case WhoopUUID.dataFromStrap: return .data
            case WhoopUUID.memfault: return .memfault
            case WhoopUUID.heartRateMeasurement: return .standardHeartRate
            case WhoopUUID.batteryLevel: return .battery
            default: return .other
            }
        }
    }

    public struct Record: Equatable, Sendable {
        public var time: Date
        public var channel: Channel
        public var bytes: [UInt8]

        public init(time: Date, channel: Channel, bytes: [UInt8]) {
            self.time = time
            self.channel = channel
            self.bytes = bytes
        }
    }

    /// One record as bytes (no file header). Payloads over 65 535 bytes are cut (BLE packets never are).
    public static func encode(_ record: Record) -> [UInt8] {
        let bytes = Array(record.bytes.prefix(Int(UInt16.max)))
        let ms = UInt64(max(0, (record.time.timeIntervalSince1970 * 1000).rounded()))
        var out: [UInt8] = [marker]
        out.reserveCapacity(recordOverhead + bytes.count)
        for shift in stride(from: 0, to: 64, by: 8) { out.append(UInt8(truncatingIfNeeded: ms >> UInt64(shift))) }
        out.append(record.channel.rawValue)
        out.append(UInt8(truncatingIfNeeded: bytes.count))
        out.append(UInt8(truncatingIfNeeded: bytes.count >> 8))
        out.append(contentsOf: bytes)
        return out
    }

    /// Reads a whole file (header optional). Stops quietly at a cut-off or damaged tail.
    public static func decode(_ data: [UInt8]) -> [Record] {
        var index = data.starts(with: header) ? header.count : 0
        var records: [Record] = []
        while index + recordOverhead <= data.count, data[index] == marker {
            var ms: UInt64 = 0
            for offset in 0..<8 { ms |= UInt64(data[index + 1 + offset]) << UInt64(8 * offset) }
            let channel = Channel(rawValue: data[index + 9]) ?? .other
            let length = Int(data[index + 10]) | Int(data[index + 11]) << 8
            let start = index + recordOverhead
            guard start + length <= data.count else { break }
            records.append(Record(time: Date(timeIntervalSince1970: Double(ms) / 1000),
                                  channel: channel, bytes: Array(data[start..<start + length])))
            index = start + length
        }
        return records
    }

    /// Turns archived packets back into heart readings, exactly as if they arrived again:
    /// live WHOOP packets and standard heart-rate packets get the time they arrived,
    /// stored history records keep the band's own time. One reading per second.
    public static func heartReadings(from records: [Record], now: Date = Date()) -> [HeartReading] {
        var assemblers: [Channel: FrameAssembler] = [:]
        var readings: [HeartReading] = []
        var history: [HeartSample] = []
        for record in records.sorted(by: { $0.time < $1.time }) {
            switch record.channel {
            case .standardHeartRate:
                if let measurement = HeartRateMeasurement.parse(record.bytes), measurement.beatsPerMinute > 0 {
                    readings.append(HeartReading(time: record.time, bpm: measurement.beatsPerMinute,
                                                 rrMs: measurement.rrIntervalsMs.map { Int($0.rounded()) }))
                }
            case .commandFromStrap, .events, .data:
                var assembler = assemblers[record.channel] ?? FrameAssembler()
                let frames = assembler.feed(record.bytes)
                assemblers[record.channel] = assembler
                for frame in frames {
                    guard let sample = HeartSampleDecoder.decode(frame), sample.hasReading else { continue }
                    if sample.timestamp == nil {
                        readings.append(HeartReading(time: record.time, bpm: sample.heartRate, rrMs: sample.rrIntervalsMs))
                    } else {
                        history.append(sample)
                    }
                }
            default:
                continue
            }
        }
        readings += HistorySync.readings(from: history, now: now)
        return HeartReadingMerge.deduplicated(readings.filter { $0.bpm <= 240 })
    }

    /// Motion and skin temperature from stored history records in the archive, one per second.
    public static func bodySamples(from records: [Record]) -> [BodySample] {
        var assemblers: [Channel: FrameAssembler] = [:]
        var body: [BodySample] = []
        for record in records.sorted(by: { $0.time < $1.time }) where [.commandFromStrap, .events, .data].contains(record.channel) {
            var assembler = assemblers[record.channel] ?? FrameAssembler()
            let frames = assembler.feed(record.bytes)
            assemblers[record.channel] = assembler
            body += frames.compactMap(BodySampleDecoder.decode)
        }
        return BodySampleCodec.deduplicated(body)
    }

    /// "2026-12-21" for a day file name, in the given calendar.
    public static func fileStem(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
