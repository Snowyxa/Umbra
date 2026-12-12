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
        let padding = (4 - (3 + arguments.count) % 4) % 4
        return arguments + [UInt8](repeating: 0, count: padding)
    }

    public static func setFrame(wakeAt date: Date, sequence: UInt8) -> WhoopFrame? {
        let seconds = date.timeIntervalSince1970.rounded(.down)
        guard let epoch = UInt32(exactly: seconds) else { return nil }
        let arguments = [revision, slot] + LittleEndian.bytes(epoch) + hapticSettings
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
