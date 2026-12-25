import XCTest
@testable import UmbraKit

final class BandClockTests: XCTestCase {
    /// A band with a clock of its own.
    private final class Band {
        var offset: TimeInterval
        /// Says "done" but keeps its old time.
        var ignoresSet = false
        var sent: [(command: WhoopCommand, arguments: [UInt8])] = []
        private var sequence: UInt8 = 0

        init(offset: TimeInterval) { self.offset = offset }

        var send: BandClock.Send {
            { [unowned self] command, arguments in
                self.sequence += 1
                self.sent.append((command, arguments))
                return self.sequence
            }
        }

        func answer(now: Date) -> WhoopFrame {
            let last = sent.last!
            var body: [UInt8] = []
            if last.command == .setClock {
                let seconds = TimeInterval(last.arguments.uint32LE(at: 0)!)
                if !ignoresSet { offset = seconds - now.timeIntervalSince1970 }
            } else {
                body = LittleEndian.bytes(UInt32(now.timeIntervalSince1970 + offset)) + [0, 0, 0, 0]
            }
            return WhoopFrame(payload: [0x24, 0x01, last.command.rawValue, sequence, 1] + body)
        }
    }

    private let now = Date(timeIntervalSince1970: 1_766_000_000)

    private func check(_ band: Band) -> BandClock {
        var clock = BandClock()
        clock.start(now: now, send: band.send)
        for _ in 0..<20 where clock.isChecking {
            clock.receive(band.answer(now: now), now: now, send: band.send)
        }
        XCTAssertFalse(clock.isChecking)
        return clock
    }

    func testARightClockIsLeftAlone() {
        let band = Band(offset: 3)
        let clock = check(band)
        XCTAssertTrue(clock.isRight)
        XCTAssertEqual(band.sent.map(\.command), [.getClock])
    }

    func testAWrongClockIsSetAndReadAgain() {
        for offset in [-1_765_000_000.0, 86_400] {
            let band = Band(offset: offset)
            let clock = check(band)
            XCTAssertTrue(clock.isRight)
            XCTAssertEqual(band.sent.map(\.command), [.getClock, .setClock, .getClock])
            XCTAssertEqual(clock.wasOffBy ?? 0, offset, accuracy: 1)
        }
    }

    func testDoneIsNotBelievedWithoutProof() {
        let band = Band(offset: -5000)
        band.ignoresSet = true
        let clock = check(band)
        XCTAssertFalse(clock.isRight)
        XCTAssertEqual(clock.timesSet, BandClock.maximumSets)
    }

    func testASilentBandIsSetOnceAndNeverBlocks() {
        let band = Band(offset: 0)
        var clock = BandClock()
        clock.start(now: now, send: band.send)
        for second in 1...12 { clock.checkTimeout(now: now.addingTimeInterval(Double(second)), send: band.send) }
        XCTAssertFalse(clock.isChecking)
        XCTAssertFalse(clock.isRight)
        XCTAssertEqual(band.sent.map(\.command), [.getClock, .setClock, .getClock])
    }

    func testAMessageStampedNowProvesTheClock() {
        func event(_ time: Date) -> WhoopFrame {
            WhoopFrame(payload: [0x30, 0, 3, 0] + LittleEndian.bytes(UInt32(time.timeIntervalSince1970)) + [0, 0, 0, 0])
        }
        let band = Band(offset: 0)
        var clock = BandClock()
        clock.receive(event(now.addingTimeInterval(-7200)), now: now, send: band.send)
        XCTAssertFalse(clock.isRight, "An old message from the memory proves nothing")
        clock.receive(event(now.addingTimeInterval(-2)), now: now, send: band.send)
        XCTAssertTrue(clock.isRight)
    }

    func testAProvenClockIsNotSet() {
        let band = Band(offset: -5000)
        var clock = BandClock()
        clock.start(now: now, send: band.send)
        let stamp = LittleEndian.bytes(UInt32(now.timeIntervalSince1970))
        clock.receive(WhoopFrame(payload: [0x30, 0, 3, 0] + stamp + [0, 0, 0, 0]), now: now, send: band.send)
        clock.receive(band.answer(now: now), now: now, send: band.send)
        XCTAssertFalse(clock.isChecking)
        XCTAssertTrue(clock.isRight)
        XCTAssertEqual(band.sent.map(\.command), [.getClock], "The answer was misread, the clock is fine")
    }

    func testTheBytes() {
        // Seconds, lowest byte first, then zeros up to a multiple of four with the three command bytes.
        XCTAssertEqual(BandClock.setArguments(Date(timeIntervalSince1970: 0x5F000001)), [1, 0, 0, 0x5F, 0, 0, 0, 0, 0])
    }

    func testWrongDatesAreOnlyLetGoWhenTheClockIsRight() {
        XCTAssertFalse(HistorySync.mayFree(received: 100, usable: 10, clockIsRight: false))
        XCTAssertTrue(HistorySync.mayFree(received: 100, usable: 10, clockIsRight: true))
        XCTAssertTrue(HistorySync.mayFree(received: 100, usable: 90, clockIsRight: false))
        XCTAssertTrue(HistorySync.mayFree(received: 0, usable: 0, clockIsRight: false))
    }
}
