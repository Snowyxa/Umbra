import Foundation

/// Keeps the band's clock right.
///
/// The band stamps everything it records with its own clock. After an empty battery that clock can be
/// lost: then the band stops saving, or saves with impossible dates. On every connection Umbra reads the
/// clock, sets it when it's off, and reads it again. The band can say "done" without changing anything,
/// so only the clock itself (or a message it stamps right now) counts as proof.
///
/// Command numbers and layout: see docs/ACKNOWLEDGEMENTS.md.
public struct BandClock: Sendable {
    public typealias Send = HistorySync.Send

    private enum Phase: Equatable, Sendable {
        case idle
        case reading(UInt8)
        case setting(UInt8)
        case settled
    }

    /// Further off than this: set it.
    public static let tolerance: TimeInterval = 60
    /// No answer for this long: carry on without it.
    public static let silenceLimit: TimeInterval = 2
    static let maximumSets = 2

    /// The band's clock was seen to be right on this connection.
    public private(set) var isRight = false
    /// How far off the clock was when Umbra first read it (band minus phone, in seconds).
    public private(set) var wasOffBy: TimeInterval?
    /// How often Umbra set the clock on this connection.
    public private(set) var timesSet = 0
    private var phase = Phase.idle
    private var lastStep = Date.distantPast

    public init() {}

    public var isChecking: Bool { phase != .idle && phase != .settled }

    public mutating func start(now: Date, send: Send) {
        self = BandClock()
        read(now: now, send: send)
    }

    /// Feed every frame from the band.
    public mutating func receive(_ frame: WhoopFrame, now: Date, send: Send) {
        if frame.packetType == .event, let seconds = frame.payload.uint32LE(at: 4),
           abs(TimeInterval(seconds) - now.timeIntervalSince1970) <= Self.tolerance {
            // Stamped with this very moment, so the clock is right.
            isRight = true
            return
        }
        // Result 2 means "busy, answer follows".
        guard let response = CommandResponse(frame: frame), response.result != 2 else { return }
        switch phase {
        case .reading(let sequence) where response.command == WhoopCommand.getClock.rawValue
            && response.originSequence == sequence:
            guard response.result == 1, let seconds = response.body.uint32LE(at: 0) else {
                noReading(now: now, send: send)
                return
            }
            let offset = TimeInterval(seconds) - now.timeIntervalSince1970
            if wasOffBy == nil { wasOffBy = offset }
            // A message stamped right now is stronger proof than this answer: then there's nothing to set.
            if abs(offset) <= Self.tolerance { isRight = true }
            if isRight || timesSet >= Self.maximumSets { phase = .settled } else { set(now: now, send: send) }
        case .setting(let sequence) where response.command == WhoopCommand.setClock.rawValue
            && response.originSequence == sequence:
            read(now: now, send: send)
        default:
            break
        }
    }

    /// Call every second while checking.
    public mutating func checkTimeout(now: Date, send: Send) {
        guard now.timeIntervalSince(lastStep) > Self.silenceLimit else { return }
        switch phase {
        case .reading: noReading(now: now, send: send)
        case .setting: read(now: now, send: send)
        case .idle, .settled: break
        }
    }

    /// The band doesn't tell its time. Setting it once does no harm: it's the right time.
    private mutating func noReading(now: Date, send: Send) {
        if timesSet == 0, !isRight { set(now: now, send: send) } else { phase = .settled }
    }

    private mutating func read(now: Date, send: Send) {
        lastStep = now
        phase = send(.getClock, WhoopFrame.padded([])).map { Phase.reading($0) } ?? .settled
    }

    private mutating func set(now: Date, send: Send) {
        lastStep = now
        guard let arguments = Self.setArguments(now), let sequence = send(.setClock, arguments) else {
            phase = .settled
            return
        }
        timesSet += 1
        phase = .setting(sequence)
    }

    /// Whole seconds since 1970, then the part of a second (left at 0).
    static func setArguments(_ now: Date) -> [UInt8]? {
        UInt32(exactly: now.timeIntervalSince1970.rounded()).map {
            WhoopFrame.padded(LittleEndian.bytes($0) + [0, 0, 0, 0])
        }
    }
}
