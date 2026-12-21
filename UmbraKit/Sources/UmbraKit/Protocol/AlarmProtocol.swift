import Foundation

/// Haptic wake alarm stored on the band itself, so it fires even if the phone is off.
/// Byte layout follows WhoopBLE (MIT), which reports it working on WHOOP 5.0.
public enum AlarmProtocol {
    static let revision: UInt8 = 4
    static let slot: UInt8 = 1
    static let clearRevision: UInt8 = 2
    /// Fractional ticks, haptic effects, loop control, repeats, duration and crescendo.
    static let hapticSettings: [UInt8] = [0, 0, 47, 152, 0, 0, 0, 0, 0, 0, 0, 0, 7, 30, 0]

    public enum Schedule: Equatable, Sendable {
        /// The band reports no alarm, or it could not read its storage.
        case unknown
        case scheduled(Date)
    }

    /// Commands are padded with zeros so `[type][seq][cmd] + arguments` is a multiple of 4 bytes.
    static func padded(_ arguments: [UInt8]) -> [UInt8] {
        WhoopFrame.padded(arguments)
    }

    /// How hard the alarm buzzes.
    ///
    /// The band's motor driver looks like a TI DRV2605: bytes 2–9 of the haptic settings match its
    /// 8-step waveform sequence, where 1–123 pick a built-in effect and values with the top bit set are
    /// pauses of (value − 128) × 10 ms. WhoopBLE's pattern is [47, 152] = "Buzz 1, 100 %", pause 240 ms.
    /// The other levels swap in neighbouring effects from the same built-in library.
    public enum Strength: String, Codable, CaseIterable, Sendable {
        case light, standard, strong, maximum

        public var title: String {
            switch self {
            case .light: return "Light"
            case .standard: return "Standard"
            case .strong: return "Strong"
            case .maximum: return "Maximum"
            }
        }

        /// Waveform steps for the motor driver.
        var waveform: [UInt8] {
            switch self {
            case .light: return [49, 152]       // Buzz 3, 60 %; pause 240 ms
            case .standard: return [47, 152]    // Buzz 1, 100 %; pause 240 ms
            case .strong: return [14, 152]      // Strong buzz, 100 %; pause 240 ms
            case .maximum: return [16, 132]     // 1 s alert, 100 %; pause 40 ms
            }
        }
    }

    static func settings(for strength: Strength) -> [UInt8] {
        var settings = hapticSettings
        settings[2] = strength.waveform[0]
        settings[3] = strength.waveform[1]
        return settings
    }

    public static func setFrame(wakeAt date: Date, sequence: UInt8, strength: Strength = .standard) -> WhoopFrame? {
        let seconds = date.timeIntervalSince1970.rounded(.down)
        guard let epoch = UInt32(exactly: seconds) else { return nil }
        let arguments = [revision, slot] + LittleEndian.bytes(epoch) + settings(for: strength)
        return .command(.setAlarm, sequence: sequence, arguments: padded(arguments))
    }

    public static func readFrame(sequence: UInt8) -> WhoopFrame {
        .command(.readAlarm, sequence: sequence, arguments: padded([revision, slot]))
    }

    public static func clearFrame(sequence: UInt8) -> WhoopFrame {
        .command(.clearAlarm, sequence: sequence, arguments: padded([clearRevision, slot]))
    }

    public static func stopFrame(sequence: UInt8) -> WhoopFrame {
        .command(.stopHaptics, sequence: sequence, arguments: padded([1]))
    }

    /// Reads the body of a `readAlarm` response.
    public static func schedule(fromResponseBody body: [UInt8]) -> Schedule? {
        let recordLength = 21
        let paddedLength = 23
        guard body.count == recordLength || body.count == paddedLength,
              body.starts(with: [revision, slot]),
              body.dropFirst(recordLength).allSatisfy({ $0 == 0 }),
              let epoch = body.uint32LE(at: 2) else { return nil }
        return epoch == 0 ? .unknown : .scheduled(Date(timeIntervalSince1970: TimeInterval(epoch)))
    }
}

/// Hands out command sequence numbers 1…255, then wraps around.
public struct CommandSequencer: Sendable {
    private var next: UInt8

    public init(start: UInt8 = 1) {
        next = start == 0 ? 1 : start
    }

    public mutating func take() -> UInt8 {
        let value = next
        next = next == UInt8.max ? 1 : next + 1
        return value
    }
}
