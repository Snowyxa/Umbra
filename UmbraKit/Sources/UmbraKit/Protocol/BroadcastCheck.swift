import Foundation

/// Finds a heart rate broadcast that another app left on.
///
/// Broadcasting is what drains the band fastest, and the band remembers the setting by itself. Switched on in
/// WHOOP's app long ago, it keeps going while Umbra's switch says off. So Umbra asks the band. Only when the
/// band answers "on" does Umbra write "off", and then it asks again: the band's "done" alone proves nothing.
///
/// Layout (facts from NOOP's protocol notes, see docs/ACKNOWLEDGEMENTS.md): version 1, a name of 32 bytes and a
/// value of 32 bytes, both filled up with zeros. The value is the character "0", "1" or "2"; only "1" is on.
public struct BroadcastCheck: Sendable {
    public typealias Send = HistorySync.Send

    public enum Result: Equatable, Sendable {
        /// It was already off.
        case off
        /// It was on, and it's off now.
        case switchedOff
        /// It was on and stayed on.
        case stillOn
        /// This firmware doesn't tell.
        case unknown
    }

    private enum Phase: Equatable, Sendable {
        case idle
        case reading(UInt8)
        case writing(UInt8)
        case confirming(UInt8)
    }

    static let key = "whoop_live_hr_in_adv_ind_pkt"
    static let fieldLength = 32
    static let silenceLimit: TimeInterval = 5

    public private(set) var result: Result?
    private var phase = Phase.idle
    private var lastStep = Date.distantPast

    public init() {}

    public var isRunning: Bool { phase != .idle }

    public mutating func start(now: Date, send: Send) {
        self = BroadcastCheck()
        lastStep = now
        if let sequence = send(.getDeviceConfigValue, Self.readArguments) { phase = .reading(sequence) } else { finish(.unknown) }
    }

    /// Feed every frame from the band.
    public mutating func receive(_ frame: WhoopFrame, now: Date, send: Send) {
        // Result 2 means "busy, answer follows".
        guard isRunning, let response = CommandResponse(frame: frame), response.result != 2 else { return }
        switch phase {
        case .reading(let sequence) where Self.answers(response, .getDeviceConfigValue, sequence):
            switch Self.value(in: response) {
            case "1":
                lastStep = now
                if let sequence = send(.setDeviceConfigValue, Self.offArguments) { phase = .writing(sequence) } else { finish(.stillOn) }
            case "0", "2": finish(.off)
            default: finish(.unknown)
            }
        case .writing(let sequence) where Self.answers(response, .setDeviceConfigValue, sequence):
            confirm(now: now, send: send)
        case .confirming(let sequence) where Self.answers(response, .getDeviceConfigValue, sequence):
            let value = Self.value(in: response)
            finish(value == "0" || value == "2" ? .switchedOff : .stillOn)
        default:
            break
        }
    }

    /// Call every second or so while running.
    public mutating func checkTimeout(now: Date, send: Send) {
        guard isRunning, now.timeIntervalSince(lastStep) > Self.silenceLimit else { return }
        switch phase {
        case .writing: confirm(now: now, send: send)
        case .confirming: finish(.stillOn)
        case .reading: finish(.unknown)
        case .idle: break
        }
    }

    /// Your own switch was used meanwhile: that decides.
    public mutating func cancel() { phase = .idle }

    // MARK: - Private

    private mutating func confirm(now: Date, send: Send) {
        lastStep = now
        if let sequence = send(.getDeviceConfigValue, Self.readArguments) { phase = .confirming(sequence) } else { finish(.stillOn) }
    }

    private mutating func finish(_ result: Result) {
        self.result = result
        phase = .idle
    }

    static var readArguments: [UInt8] { WhoopFrame.padded([1] + field(key)) }
    static var offArguments: [UInt8] { WhoopFrame.padded([1] + field(key) + field("0")) }

    private static func field(_ text: String) -> [UInt8] {
        let bytes = Array(text.utf8)
        return bytes + [UInt8](repeating: 0, count: fieldLength - bytes.count)
    }

    private static func answers(_ response: CommandResponse, _ command: WhoopCommand, _ sequence: UInt8) -> Bool {
        response.command == command.rawValue && response.originSequence == sequence
    }

    /// The value, only when the answer is complete and about this very setting.
    private static func value(in response: CommandResponse) -> String? {
        let body = response.body
        guard response.result == 1, body.count >= 1 + 2 * fieldLength, body[0] == 1,
              Array(body[1...fieldLength]) == field(key) else { return nil }
        let value = body[(1 + fieldLength)..<(1 + 2 * fieldLength)].prefix { $0 != 0 }
        return String(bytes: value, encoding: .utf8)
    }
}
