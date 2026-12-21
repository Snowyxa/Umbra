import Foundation

/// Downloads what the band kept in its own memory ("history"), the way the WHOOP app does.
///
/// The big picture:
///  1. Ask what the band has stored (`getDataRange`, 0x22).
///  2. Ask it to send that history (`sendHistoricalData`, 0x16).
///  3. The band sends chunks: metadata START, records, metadata END.
///  4. Umbra saves the chunk first, then acks it (`historicalDataResult`, 0x17) so the band can free that memory.
///  5. Repeat until metadata COMPLETE.
///
/// Firmware that locks history refuses or stays silent. Then the outcome is `.locked`
/// and Umbra keeps working on live data, exactly as before. Every connection tries again,
/// so an unlocked band starts syncing by itself.
///
/// Layouts follow WhoopBLE (MIT), see ACKNOWLEDGEMENTS.md. Payload sizes in this file
/// do not include the CRC32 trailer (WhoopBLE's do, so theirs are 4 bytes bigger).
public struct HistorySync: Sendable {
    /// Sends a command with arguments; returns the sequence number used, or nil when the band isn't ready.
    public typealias Send = (WhoopCommand, [UInt8]) -> UInt8?

    public enum Outcome: Equatable, Sendable {
        case idle
        case running
        /// Everything stored on the band has been downloaded.
        case completed
        /// The band refused or never answered: history is locked, live data only.
        case locked
        /// Something unexpected; nothing was acked, so the band keeps its data for next time.
        case failed(String)
    }

    /// One finished chunk. Save `samples` first; then, if `canAcknowledge`, call `acknowledge`.
    public struct Chunk: Equatable, Sendable {
        public var samples: [HeartSample]
        /// Motion and skin temperature from the same records.
        public var body: [BodySample] = []
        public var canAcknowledge: Bool
    }

    enum MetadataKind: UInt8 {
        case start = 1
        case end = 2
        case complete = 3
    }

    private enum Phase: Equatable, Sendable {
        case idle
        case range(UInt8)
        case request(UInt8)
        case betweenChunks
        case chunk(frames: UInt32)
        case awaitingSave(token: [UInt8])
        case acknowledging(UInt8, token: [UInt8])
        case done
    }

    /// No answer to a request for this long: the band is locked (or has nothing to say).
    public static let silenceLimit: TimeInterval = 12
    /// A chunk that stops arriving half-way for this long has failed.
    public static let stallLimit: TimeInterval = 30
    /// End-of-chunk cursors that mean "nothing to trim".
    static let specialCursors: Set<UInt32> = [0xFFFF_FFFF, 0xFEFE_FEFE, 0xFDFD_FDFD]

    public private(set) var outcome: Outcome = .idle
    /// Chunks saved and acked in this run.
    public private(set) var chunksSaved = 0
    /// Heart readings received in this run (for "Downloading… 1 234 readings").
    public private(set) var samplesReceived = 0
    private var phase = Phase.idle
    private var lastProgress = Date.distantPast
    private var samples: [HeartSample] = []
    private var body: [BodySample] = []
    private var lastAcknowledgedToken: [UInt8]?
    private var sawChunk = false

    public init() {}

    public var isRunning: Bool { outcome == .running }

    // MARK: - Steps

    public mutating func start(now: Date, send: Send) {
        guard !isRunning else { return }
        self = HistorySync()
        guard let sequence = send(.getDataRange, [0x00]) else {
            outcome = .failed("band not ready")
            return
        }
        outcome = .running
        phase = .range(sequence)
        lastProgress = now
    }

    /// Feed every frame from the band. Returns a chunk when one has fully arrived.
    public mutating func receive(_ frame: WhoopFrame, now: Date, send: Send) -> Chunk? {
        guard isRunning else { return nil }
        switch frame.packetType {
        case .commandResponse:
            if let response = CommandResponse(frame: frame) {
                handle(response, now: now, send: send)
            }
            return nil
        case .metadata:
            return handleMetadata(frame.payload, now: now)
        case .historicalData:
            guard case .chunk(let frames) = phase else { return nil }
            phase = .chunk(frames: frames + 1)
            lastProgress = now
            if let sample = HeartSampleDecoder.decode(frame), sample.hasReading {
                samples.append(sample)
                samplesReceived += 1
            }
            if let sample = BodySampleDecoder.decode(frame) { body.append(sample) }
            return nil
        case .event, .consoleLogs, .historicalIMU:
            // The band counts these inside a chunk too (stored motion included; its bytes are kept in the raw archive).
            if case .chunk(let frames) = phase {
                phase = .chunk(frames: frames + 1)
                lastProgress = now
            }
            return nil
        default:
            return nil
        }
    }

    /// Call after the chunk's samples are safely saved. Tells the band it may free that memory.
    public mutating func acknowledge(now: Date, send: Send) {
        guard case .awaitingSave(let token) = phase else { return }
        if token == lastAcknowledgedToken {
            phase = .betweenChunks
            return
        }
        guard let sequence = send(.historicalDataResult, [0x01] + token) else {
            fail("band not ready")
            return
        }
        phase = .acknowledging(sequence, token: token)
        lastProgress = now
    }

    /// Call every few seconds while running. Ends a run the band stopped answering.
    public mutating func checkTimeout(now: Date) {
        guard isRunning else { return }
        let waited = now.timeIntervalSince(lastProgress)
        switch phase {
        case .range, .request:
            if waited > Self.silenceLimit { finish(.locked) }
        case .betweenChunks:
            if waited > Self.silenceLimit { finish(sawChunk ? .completed : .locked) }
        case .chunk, .acknowledging, .awaitingSave:
            if waited > Self.stallLimit { fail("stalled") }
        case .idle, .done:
            break
        }
    }

    /// The band disconnected or the app stopped the sync.
    public mutating func cancel(reason: String) {
        if isRunning { fail(reason) }
    }

    // MARK: - Turning samples into saved readings

    /// Band records → readings worth saving. Drops empty readings and impossible times
    /// (a band whose clock was never set reports dates near 1970).
    public static func readings(from samples: [HeartSample], now: Date) -> [HeartReading] {
        let earliest = Date(timeIntervalSince1970: 1_672_531_200) // 1 Jan 2023
        let latest = now.addingTimeInterval(10 * 60)
        return samples.compactMap { sample in
            guard let time = sample.timestamp, sample.hasReading, sample.heartRate <= 240,
                  time >= earliest, time <= latest else { return nil }
            return HeartReading(time: time, bpm: sample.heartRate, rrMs: sample.rrIntervalsMs)
        }
    }

    // MARK: - Private

    private mutating func handle(_ response: CommandResponse, now: Date, send: Send) {
        // Result 2 means "busy, answer follows"; wait for the real one.
        if response.result == 2 { return }
        switch phase {
        case .range(let expected) where response.command == WhoopCommand.getDataRange.rawValue
            && response.originSequence == expected:
            guard response.result == 1 else { finish(.locked); return }
            guard let sequence = send(.sendHistoricalData, [0x00]) else { fail("band not ready"); return }
            phase = .request(sequence)
            lastProgress = now
        case .request(let expected) where response.command == WhoopCommand.sendHistoricalData.rawValue
            && response.originSequence == expected:
            guard response.result == 1 else { finish(.locked); return }
            phase = .betweenChunks
            lastProgress = now
        case .acknowledging(let expected, let token) where response.command == WhoopCommand.historicalDataResult.rawValue
            && response.originSequence == expected:
            guard response.result == 1 else { fail("ack refused"); return }
            lastAcknowledgedToken = token
            chunksSaved += 1
            phase = .betweenChunks
            lastProgress = now
        default:
            break
        }
    }

    private mutating func handleMetadata(_ payload: [UInt8], now: Date) -> Chunk? {
        guard payload.count >= 3, let kind = MetadataKind(rawValue: payload[2]) else { return nil }
        switch kind {
        case .start:
            guard case .betweenChunks = phase else { fail("unexpected chunk start"); return nil }
            phase = .chunk(frames: 0)
            samples = []
            body = []
            sawChunk = true
            lastProgress = now
            return nil

        case .end:
            guard case .chunk(let frames) = phase else {
                // A repeated END for the chunk we're already acking: ignore.
                if case .acknowledging = phase { return nil }
                fail("unexpected chunk end")
                return nil
            }
            guard payload.count >= 21, let reported = payload.uint32LE(at: 9) else {
                fail("short chunk end")
                return nil
            }
            let token = Array(payload[13..<21])
            let cursor = token.uint32LE(at: 0) ?? 0
            let chunk = Chunk(samples: samples, body: body, canAcknowledge: false)
            samples = []
            body = []
            lastProgress = now

            if frames == 0, reported == 0, token.allSatisfy({ $0 == 0xFF }) {
                // Empty history: nothing stored on the band.
                finish(.completed)
                return nil
            }
            if Self.specialCursors.contains(cursor) {
                finish(.completed)
                return chunk.samples.isEmpty && chunk.body.isEmpty ? nil : chunk
            }
            guard frames > 0, frames == reported else {
                // Keep what arrived, but don't ack: the band keeps it and resends next time.
                fail("chunk count \(frames) ≠ \(reported)")
                return chunk.samples.isEmpty && chunk.body.isEmpty ? nil : chunk
            }
            phase = .awaitingSave(token: token)
            return Chunk(samples: chunk.samples, body: chunk.body, canAcknowledge: true)

        case .complete:
            finish(.completed)
            return nil
        }
    }

    private mutating func finish(_ result: Outcome) {
        outcome = result
        phase = .done
    }

    private mutating func fail(_ reason: String) {
        finish(.failed(reason))
    }
}

/// What Umbra knows about the band's memory, shown on the band page.
public enum HistoryAccess: String, Codable, Sendable {
    /// Not tried yet.
    case unknown
    /// History downloads work.
    case available
    /// The band's firmware locks history: only live data while connected.
    case liveOnly

    public var label: String {
        switch self {
        case .unknown: return "Checking…"
        case .available: return "Syncing history"
        case .liveOnly: return "Live only (locked)"
        }
    }

    /// The next value after a sync run ends. Failures keep what we knew.
    public func after(_ outcome: HistorySync.Outcome, chunksSaved: Int) -> HistoryAccess {
        switch outcome {
        case .completed: return .available
        case .locked: return chunksSaved > 0 ? .available : .liveOnly
        case .failed: return chunksSaved > 0 ? .available : self
        case .idle, .running: return self
        }
    }
}
