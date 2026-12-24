import Foundation

// Decoders for the packets Umbra uses. Offsets count from the first payload
// byte (the packet type). The CRC32 trailer is already removed.

/// The band's answer to a command: `[0x24][?][command][origin seq][result] body…`.
public struct CommandResponse: Equatable, Sendable {
    public var command: UInt8
    public var originSequence: UInt8
    public var result: UInt8
    public var body: [UInt8]

    public init?(frame: WhoopFrame) {
        let payload = frame.payload
        guard frame.packetType == .commandResponse, payload.count >= 5 else { return nil }
        command = payload[2]
        originSequence = payload[3]
        result = payload[4]
        body = Array(payload[5...])
    }
}

/// Battery changes arrive as events on the events channel.
public struct BatteryUpdate: Equatable, Sendable {
    public var percentage: Double?
    public var isCharging: Bool?

    public init(percentage: Double? = nil, isCharging: Bool? = nil) {
        self.percentage = percentage
        self.isCharging = isCharging
    }
}

public enum BatteryDecoder {
    private enum Event: UInt8 {
        case level = 3
        case chargingOn = 7
        case chargingOff = 8
    }

    /// Battery event on the WHOOP events channel.
    /// Layout from WhoopBLE (MIT): byte 2 = event, bytes 10–11 = body length − 12,
    /// bytes 13–14 = battery in tenths of a percent, byte 22 bit 0 = charging.
    public static func decode(_ frame: WhoopFrame) -> BatteryUpdate? {
        let payload = frame.payload
        let bodyEnd = payload.count
        guard frame.packetType == .event,
              bodyEnd >= 12,
              let declared = payload.uint16LE(at: 10),
              Int(declared) == bodyEnd - 12,
              let event = Event(rawValue: payload[2]) else { return nil }

        switch event {
        case .chargingOn:
            return BatteryUpdate(isCharging: true)
        case .chargingOff:
            return BatteryUpdate(isCharging: false)
        case .level:
            guard bodyEnd > 22, let tenths = payload.uint16LE(at: 13), tenths <= 1000 else { return nil }
            return BatteryUpdate(percentage: Double(tenths) / 10, isCharging: payload[22] & 1 != 0)
        }
    }

    /// True for an event from the band's memory. Old charger events come along with a download
    /// and say nothing about now.
    public static func isFromMemory(_ frame: WhoopFrame, now: Date) -> Bool {
        guard frame.packetType == .event, let seconds = frame.payload.uint32LE(at: 4) else { return false }
        return now.timeIntervalSince1970 - TimeInterval(seconds) > 120
    }

    /// Standard Bluetooth Battery Level characteristic (0x2A19): one byte, 0–100.
    public static func decodeStandardLevel(_ bytes: [UInt8]) -> Double? {
        guard bytes.count == 1, bytes[0] <= 100 else { return nil }
        return Double(bytes[0])
    }
}

/// Live and stored heart-rate samples.
public struct HeartSample: Equatable, Sendable {
    /// 0 means "no reading" (band not on the wrist, or still locking on).
    public var heartRate: Int
    public var rrIntervalsMs: [Int]
    /// Band time for stored records. `nil` for live packets (use the time received).
    public var timestamp: Date?

    public init(heartRate: Int, rrIntervalsMs: [Int], timestamp: Date? = nil) {
        self.heartRate = heartRate
        self.rrIntervalsMs = rrIntervalsMs
        self.timestamp = timestamp
    }

    public var hasReading: Bool { heartRate > 0 }
}

public enum HeartSampleDecoder {
    /// Full realtime packets are at least this long (payload + CRC32, as WhoopBLE counts it).
    static let fullRealtimeLengthWithTrailer = 57
    static let historyRecordType: UInt8 = 0x12

    public static func decode(_ frame: WhoopFrame) -> HeartSample? {
        let payload = frame.payload
        switch frame.packetType {
        case .realtimeData:
            if payload.count + WhoopFrame.trailerLength >= fullRealtimeLengthWithTrailer {
                // Full packet: heart rate at 22. Beat gaps are not mapped yet.
                return HeartSample(heartRate: Int(payload[22]), rrIntervalsMs: [])
            }
            // Compact packet: 8 = heart rate, 9 = gap count, 10–11 = gap in ms.
            guard payload.count >= 12 else { return nil }
            let count = payload[9]
            let gaps = count > 0 ? [Int(payload.uint16LE(at: 10) ?? 0)] : []
            return HeartSample(heartRate: Int(payload[8]), rrIntervalsMs: gaps)

        case .historicalData:
            guard frame.recordType == historyRecordType, payload.count >= 24 else { return nil }
            let seconds = payload.uint32LE(at: 7) ?? 0
            let count = min(Int(payload[15]), 4)
            let gaps = (0..<count).compactMap { payload.uint16LE(at: 16 + 2 * $0) }.map { Int($0) }
            return HeartSample(
                heartRate: Int(payload[14]),
                rrIntervalsMs: gaps,
                timestamp: Date(timeIntervalSince1970: TimeInterval(seconds))
            )

        default:
            return nil
        }
    }
}

/// Alarm, double-tap and haptic events (WhoopBLE, MIT).
public struct BandEvent: Equatable, Sendable {
    public enum Kind: UInt8, Sendable {
        case doubleTap = 14
        case alarmScheduled = 56
        case alarmFired = 57
        case alarmCleared = 59
        case hapticsFired = 60
        case hapticsTerminated = 100
    }

    public var kind: Kind
    public var timestamp: Date

    public init?(frame: WhoopFrame) {
        let payload = frame.payload
        guard frame.packetType == .event,
              payload.count >= 12,
              let kind = Kind(rawValue: payload[2]),
              let seconds = payload.uint32LE(at: 4) else { return nil }
        self.kind = kind
        self.timestamp = Date(timeIntervalSince1970: TimeInterval(seconds))
    }
}

/// The standard Bluetooth Heart Rate Measurement (0x2A37) that any app can read.
public struct HeartRateMeasurement: Equatable, Sendable {
    public var beatsPerMinute: Int
    /// `nil` when the sensor does not report skin contact.
    public var sensorContact: Bool?
    public var energyExpendedKJ: Int?
    /// Beat gaps in milliseconds (the spec sends them in 1/1024 s).
    public var rrIntervalsMs: [Double]

    public static func parse(_ bytes: [UInt8]) -> HeartRateMeasurement? {
        guard let flags = bytes.first else { return nil }
        var index = 1

        let bpm: Int
        if flags & 0x01 != 0 {
            guard let value = bytes.uint16LE(at: index) else { return nil }
            bpm = Int(value)
            index += 2
        } else {
            guard bytes.count > index else { return nil }
            bpm = Int(bytes[index])
            index += 1
        }

        let contactSupported = flags & 0x04 != 0
        let contact: Bool? = contactSupported ? (flags & 0x02 != 0) : nil

        var energy: Int?
        if flags & 0x08 != 0 {
            guard let value = bytes.uint16LE(at: index) else { return nil }
            energy = Int(value)
            index += 2
        }

        var gaps: [Double] = []
        if flags & 0x10 != 0 {
            while let raw = bytes.uint16LE(at: index) {
                gaps.append(Double(raw) * 1000.0 / 1024.0)
                index += 2
            }
        }

        return HeartRateMeasurement(beatsPerMinute: bpm, sensorContact: contact, energyExpendedKJ: energy, rrIntervalsMs: gaps)
    }
}
