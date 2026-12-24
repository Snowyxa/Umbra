import XCTest
@testable import UmbraKit

/// History download, tested with packets laid out like WhoopBLE's captures.
/// These run without a band; the real end-to-end test needs a band on firmware that allows history.
final class HistorySyncTests: XCTestCase {
    private final class Band {
        var sent: [(command: WhoopCommand, arguments: [UInt8], sequence: UInt8)] = []
        var nextSequence: UInt8 = 10
        var ready = true

        var send: HistorySync.Send {
            { [unowned self] command, arguments in
                guard self.ready else { return nil }
                let sequence = self.nextSequence
                self.nextSequence += 1
                self.sent.append((command, arguments, sequence))
                return sequence
            }
        }

        var lastSequence: UInt8 { sent.last!.sequence }
    }

    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)
    private let token: [UInt8] = [0x34, 0x12, 0x00, 0x00, 0x07, 0x00, 0x00, 0x00]

    // MARK: Packet builders (payloads without the CRC32 trailer)

    private func response(_ command: WhoopCommand, sequence: UInt8, result: UInt8, bodyLength: Int = 3) -> WhoopFrame {
        WhoopFrame(payload: [0x24, 0x01, command.rawValue, sequence, result] + Array(repeating: 0, count: bodyLength))
    }

    private func metadata(_ kind: UInt8, count: UInt32 = 0, token: [UInt8] = []) -> WhoopFrame {
        switch kind {
        case 1:
            return WhoopFrame(payload: [0x31, 0x00, 1] + Array(repeating: 0, count: 37))
        case 2:
            var payload: [UInt8] = [0x31, 0x00, 2] + Array(repeating: 0, count: 6)
            payload += [UInt8(count & 0xFF), UInt8((count >> 8) & 0xFF), UInt8((count >> 16) & 0xFF), UInt8(count >> 24)]
            payload += token
            payload += Array(repeating: 0, count: 24 - payload.count)
            return WhoopFrame(payload: payload)
        default:
            return WhoopFrame(payload: [0x31, 0x00, 3, 0, 0, 0, 0])
        }
    }

    private func record(index: UInt32, time: Date, bpm: UInt8, gaps: [UInt16] = []) -> WhoopFrame {
        let seconds = UInt32(time.timeIntervalSince1970)
        var payload: [UInt8] = [0x2F, 0x12, 0x80]
        payload += [UInt8(index & 0xFF), UInt8((index >> 8) & 0xFF), UInt8((index >> 16) & 0xFF), UInt8(index >> 24)]
        payload += [UInt8(seconds & 0xFF), UInt8((seconds >> 8) & 0xFF), UInt8((seconds >> 16) & 0xFF), UInt8(seconds >> 24)]
        payload += [0, 0, 0] // ticks + padding
        payload += [bpm, UInt8(gaps.count)]
        for gap in gaps { payload += [UInt8(gap & 0xFF), UInt8(gap >> 8)] }
        payload += Array(repeating: 0, count: 116 - payload.count)
        return WhoopFrame(payload: payload)
    }

    private var event: WhoopFrame { WhoopFrame(payload: [0x30, 0x00, 0x05] + Array(repeating: 0, count: 13)) }

    /// Runs the sync up to "the band agreed to send history".
    private func agreed(_ band: Band) -> HistorySync {
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1, bodyLength: 67), now: t0, send: band.send)
        _ = sync.receive(response(.sendHistoricalData, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
        return sync
    }

    // MARK: Tests

    func testFullDownloadSavesThenAcksThenCompletes() {
        let band = Band()
        var sync = agreed(band)
        XCTAssertEqual(band.sent.map { $0.command }, [.getDataRange, .sendHistoricalData])
        XCTAssertEqual(band.sent[0].arguments, [0x00])
        XCTAssertTrue(sync.isRunning)

        XCTAssertNil(sync.receive(metadata(1), now: t0, send: band.send))
        let start = t0.addingTimeInterval(-3600)
        for i in 0..<3 {
            XCTAssertNil(sync.receive(record(index: UInt32(100 + i), time: start.addingTimeInterval(Double(i)), bpm: 55, gaps: [1090]), now: t0, send: band.send))
        }
        _ = sync.receive(event, now: t0, send: band.send)
        let chunk = sync.receive(metadata(2, count: 4, token: token), now: t0, send: band.send)

        XCTAssertEqual(chunk?.canAcknowledge, true)
        XCTAssertEqual(chunk?.samples.count, 3)
        XCTAssertEqual(chunk?.samples.first?.timestamp, start)
        XCTAssertEqual(chunk?.samples.first?.rrIntervalsMs, [1090])
        // Nothing is acked before the app saved the chunk.
        XCTAssertEqual(band.sent.count, 2)

        sync.acknowledge(now: t0, send: band.send)
        XCTAssertEqual(band.sent.last?.command, .historicalDataResult)
        XCTAssertEqual(band.sent.last?.arguments, [0x01] + token)
        _ = sync.receive(response(.historicalDataResult, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
        XCTAssertEqual(sync.chunksSaved, 1)

        _ = sync.receive(metadata(3), now: t0, send: band.send)
        XCTAssertEqual(sync.outcome, .completed)
        XCTAssertEqual(sync.samplesReceived, 3)
        XCTAssertEqual(HistoryAccess.unknown.after(sync.outcome, chunksSaved: sync.chunksSaved), .available)
    }

    func testRefusedRangeMeansLockedAndLiveOnly() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 0), now: t0, send: band.send)
        XCTAssertEqual(sync.outcome, .locked)
        XCTAssertEqual(band.sent.count, 1, "no history request after a refusal")
        XCTAssertEqual(HistoryAccess.unknown.after(sync.outcome, chunksSaved: 0), .liveOnly)
    }

    func testRefusedHistoryRequestMeansLocked() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
        _ = sync.receive(response(.sendHistoricalData, sequence: band.lastSequence, result: 3), now: t0, send: band.send)
        XCTAssertEqual(sync.outcome, .locked)
    }

    func testSilentBandIsLockedAfterTimeout() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        sync.checkTimeout(now: t0.addingTimeInterval(5))
        XCTAssertTrue(sync.isRunning)
        sync.checkTimeout(now: t0.addingTimeInterval(HistorySync.silenceLimit + 1))
        XCTAssertEqual(sync.outcome, .locked)
    }

    func testAgreedButNothingSentIsLocked() {
        let band = Band()
        var sync = agreed(band)
        sync.checkTimeout(now: t0.addingTimeInterval(HistorySync.silenceLimit + 1))
        XCTAssertEqual(sync.outcome, .locked)
    }

    func testUnlockedBandComesBackAutomatically() {
        // Locked last time, unlocked now: the next run marks it available again.
        XCTAssertEqual(HistoryAccess.liveOnly.after(.completed, chunksSaved: 0), .available)
        XCTAssertEqual(HistoryAccess.available.after(.locked, chunksSaved: 0), .liveOnly)
        XCTAssertEqual(HistoryAccess.available.after(.failed("disconnected"), chunksSaved: 0), .available)
    }

    func testCountMismatchKeepsSamplesButNeverAcks() {
        let band = Band()
        var sync = agreed(band)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        _ = sync.receive(record(index: 1, time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
        let chunk = sync.receive(metadata(2, count: 5, token: token), now: t0, send: band.send)
        XCTAssertEqual(chunk?.samples.count, 1)
        XCTAssertEqual(chunk?.canAcknowledge, false)
        sync.acknowledge(now: t0, send: band.send)
        XCTAssertFalse(band.sent.contains { $0.command == .historicalDataResult })
        if case .failed = sync.outcome {} else { XCTFail("expected failed, got \(sync.outcome)") }
    }

    func testSameGapThreeTimesMovesOn() {
        let band = Band()
        var sync = HistorySync()
        for attempt in 1...3 {
            sync.start(now: t0, send: band.send)
            _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
            _ = sync.receive(metadata(1), now: t0, send: band.send)
            for i in 0..<4 {
                _ = sync.receive(record(index: UInt32(i), time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
            }
            let chunk = sync.receive(metadata(2, count: 5, token: token), now: t0, send: band.send)
            XCTAssertEqual(chunk?.samples.count, 4, "What arrived is always saved")
            XCTAssertEqual(chunk?.canAcknowledge, attempt == 3)
            XCTAssertEqual(chunk?.missing, attempt == 3 ? 1 : 0)
        }
        sync.acknowledge(now: t0, send: band.send)
        XCTAssertEqual(band.sent.last?.command, .historicalDataResult)
    }

    func testABigGapIsNeverAccepted() {
        let band = Band()
        var sync = HistorySync()
        for _ in 1...5 {
            sync.start(now: t0, send: band.send)
            _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
            _ = sync.receive(metadata(1), now: t0, send: band.send)
            _ = sync.receive(record(index: 1, time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
            XCTAssertEqual(sync.receive(metadata(2, count: 5, token: token), now: t0, send: band.send)?.canAcknowledge, false)
        }
        XCTAssertFalse(band.sent.contains { $0.command == .historicalDataResult })
    }

    func testChangingGapIsNeverAccepted() {
        let band = Band()
        var sync = HistorySync()
        for attempt in 5...8 {
            sync.start(now: t0, send: band.send)
            _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
            _ = sync.receive(metadata(1), now: t0, send: band.send)
            for i in 0..<attempt {
                _ = sync.receive(record(index: UInt32(i), time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
            }
            let chunk = sync.receive(metadata(2, count: 9, token: token), now: t0, send: band.send)
            XCTAssertEqual(chunk?.canAcknowledge, false, "Different packets get lost each time: asking again helps")
        }
    }

    func testLiveEventInsideAChunkIsNoProblem() {
        let band = Band()
        var sync = agreed(band)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        _ = sync.receive(record(index: 1, time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
        _ = sync.receive(event, now: t0, send: band.send)
        let chunk = sync.receive(metadata(2, count: 1, token: token), now: t0, send: band.send)
        XCTAssertEqual(chunk?.canAcknowledge, true)
        XCTAssertEqual(chunk?.newest, t0.addingTimeInterval(-60))
    }

    func testEmptyChunkIsAcked() {
        let band = Band()
        var sync = agreed(band)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        let chunk = sync.receive(metadata(2, count: 0, token: token), now: t0, send: band.send)
        XCTAssertEqual(chunk?.canAcknowledge, true, "Without an ack the band offers it forever")
        XCTAssertNil(chunk?.newest)
        sync.acknowledge(now: t0, send: band.send)
        XCTAssertEqual(band.sent.last?.arguments, [0x01] + token)
        XCTAssertTrue(sync.isRunning)
    }

    func testDataBeforeTheAnswer() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
        let request = band.lastSequence
        // The chunk starts before the band answers the request.
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        _ = sync.receive(response(.sendHistoricalData, sequence: request, result: 1), now: t0, send: band.send)
        _ = sync.receive(record(index: 1, time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
        XCTAssertEqual(sync.receive(metadata(2, count: 1, token: token), now: t0, send: band.send)?.canAcknowledge, true)
        sync.acknowledge(now: t0, send: band.send)
        // And the next one before the answer to the ack.
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        XCTAssertTrue(sync.isRunning)
        XCTAssertEqual(sync.chunksSaved, 1)
    }

    func testLeftoversOfAnEarlierRunAreIgnored() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        _ = sync.receive(metadata(2, count: 3, token: token), now: t0, send: band.send)
        _ = sync.receive(metadata(3), now: t0, send: band.send)
        XCTAssertTrue(sync.isRunning)
        XCTAssertEqual(band.sent.count, 1)
    }

    func testARepeatedChunkIsAckedAgainButNotForever() {
        let band = Band()
        var sync = agreed(band)
        for _ in 0..<5 where sync.isRunning {
            _ = sync.receive(metadata(1), now: t0, send: band.send)
            _ = sync.receive(record(index: 1, time: t0.addingTimeInterval(-60), bpm: 60), now: t0, send: band.send)
            _ = sync.receive(metadata(2, count: 1, token: token), now: t0, send: band.send)
            sync.acknowledge(now: t0, send: band.send)
            if sync.isRunning {
                _ = sync.receive(response(.historicalDataResult, sequence: band.lastSequence, result: 1), now: t0, send: band.send)
            }
        }
        XCTAssertEqual(band.sent.filter { $0.command == .historicalDataResult }.count, HistorySync.repeatLimit)
        if case .failed = sync.outcome {} else { XCTFail("expected failed, got \(sync.outcome)") }
    }

    func testEmptyHistoryCompletesWithoutAck() {
        let band = Band()
        var sync = agreed(band)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        let chunk = sync.receive(metadata(2, count: 0, token: Array(repeating: 0xFF, count: 8)), now: t0, send: band.send)
        XCTAssertNil(chunk)
        XCTAssertEqual(sync.outcome, .completed)
        XCTAssertFalse(band.sent.contains { $0.command == .historicalDataResult })
        XCTAssertEqual(band.sent.last?.command, .abortHistoricalTransmits, "Closed the way WHOOP's app does it")
    }

    func testBusyAndForeignResponsesAreIgnored() {
        let band = Band()
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: band.lastSequence, result: 2), now: t0, send: band.send)
        _ = sync.receive(response(.getDataRange, sequence: 99, result: 0), now: t0, send: band.send)
        XCTAssertTrue(sync.isRunning)
        XCTAssertEqual(band.sent.count, 1)
    }

    func testStalledChunkFailsWithoutAck() {
        let band = Band()
        var sync = agreed(band)
        _ = sync.receive(metadata(1), now: t0, send: band.send)
        sync.checkTimeout(now: t0.addingTimeInterval(HistorySync.stallLimit + 1))
        if case .failed = sync.outcome {} else { XCTFail("expected failed") }
        XCTAssertFalse(band.sent.contains { $0.command == .historicalDataResult })
    }

    func testBandNotReady() {
        let band = Band()
        band.ready = false
        var sync = HistorySync()
        sync.start(now: t0, send: band.send)
        XCTAssertFalse(sync.isRunning)
    }

    func testFramesAreIgnoredWhenNotRunning() {
        let band = Band()
        var sync = HistorySync()
        XCTAssertNil(sync.receive(metadata(1), now: t0, send: band.send))
        XCTAssertNil(sync.receive(metadata(2, count: 1, token: token), now: t0, send: band.send))
        XCTAssertEqual(sync.outcome, .idle)
        XCTAssertTrue(band.sent.isEmpty)
    }

    func testReadingsDropImpossibleTimesAndEmptyReadings() {
        let samples = [
            HeartSample(heartRate: 58, rrIntervalsMs: [1030], timestamp: t0.addingTimeInterval(-60)),
            HeartSample(heartRate: 0, rrIntervalsMs: [], timestamp: t0.addingTimeInterval(-59)),
            HeartSample(heartRate: 60, rrIntervalsMs: [], timestamp: Date(timeIntervalSince1970: 1000)),
            HeartSample(heartRate: 60, rrIntervalsMs: [], timestamp: t0.addingTimeInterval(3600)),
            HeartSample(heartRate: 60, rrIntervalsMs: [], timestamp: nil)
        ]
        let readings = HistorySync.readings(from: samples, now: t0)
        XCTAssertEqual(readings, [HeartReading(time: t0.addingTimeInterval(-60), bpm: 58, rrMs: [1030])])
    }

    func testOverlappingLiveAndHistoryKeepOnePerSecond() {
        let base = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let live = [
            HeartReading(time: base.addingTimeInterval(0.4), bpm: 61),
            HeartReading(time: base.addingTimeInterval(1.2), bpm: 62, rrMs: [980])
        ]
        let history = [
            HeartReading(time: base, bpm: 60, rrMs: [1000, 990]),
            HeartReading(time: base.addingTimeInterval(1), bpm: 63),
            HeartReading(time: base.addingTimeInterval(2), bpm: 64)
        ]
        let merged = HeartReadingMerge.deduplicated(live + history)
        XCTAssertEqual(merged.map(\.bpm), [60, 62, 64], "more beat gaps wins; ties keep the first")
    }
}
