import XCTest
@testable import UmbraKit

/// Bluetooth data comes from outside the phone, so it's never trusted: whatever arrives, Umbra may ignore it,
/// but never crash on it. Thousands of random and half-valid packets, the same ones every run.
final class HostileInputTests: XCTestCase {
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    private func bytes(_ count: Int, _ dice: inout Dice) -> [UInt8] {
        (0..<count).map { _ in UInt8.random(in: 0...255, using: &dice) }
    }

    /// Correct checksum, real packet type, nonsense inside: the hardest case, because it gets past the first gate.
    func testNonsenseInsideValidPacketsNeverCrashes() {
        var dice = Dice(state: 1)
        var history = HistorySync()
        let now = Date(timeIntervalSince1970: 1_766_400_000)
        var sequence: UInt8 = 0
        let send: HistorySync.Send = { _, _ in sequence &+= 1; return sequence }
        history.start(now: now, send: send)
        for _ in 0..<6000 {
            var payload = bytes(Int.random(in: 0...120, using: &dice), &dice)
            if let type = WhoopPacketType.allCases.randomElement(using: &dice), !payload.isEmpty { payload[0] = type.rawValue }
            let frame = WhoopFrame(payload: payload)
            _ = BatteryDecoder.decode(frame)
            _ = HeartSampleDecoder.decode(frame)
            _ = BodySampleDecoder.decode(frame)
            _ = BandEvent(frame: frame)
            if let chunk = history.receive(frame, now: now, send: send), chunk.canAcknowledge {
                history.acknowledge(now: now, send: send)
            }
            if !history.isRunning { history = HistorySync(); history.start(now: now, send: send) }
        }
    }

    func testRandomBytesNeverCrashTheReaders() {
        var dice = Dice(state: 2)
        var assembler = FrameAssembler()
        for _ in 0..<4000 {
            var junk = bytes(Int.random(in: 0...260, using: &dice), &dice)
            if junk.count > 1, Bool.random(using: &dice) { junk[0] = 0xAA; junk[1] = 0x01 }
            _ = assembler.feed(junk)
            _ = HeartRateMeasurement.parse(junk)
            _ = BatteryDecoder.decodeStandardLevel(junk)
            _ = AlarmProtocol.schedule(fromResponseBody: junk)
            _ = DeviceInformation.text(junk)
            _ = try? WhoopFrame.decode(junk)
        }
    }

    /// Files on the phone can be cut off halfway (empty battery): the readers take what's good and stop.
    func testDamagedFilesNeverCrash() {
        var dice = Dice(state: 3)
        for _ in 0..<1500 {
            let junk = bytes(Int.random(in: 0...400, using: &dice), &dice)
            _ = HeartReadingCodec.decode(junk)
            _ = BodySampleCodec.decode(junk)
            _ = RawArchive.decode(junk)
            _ = try? BackupArchive.decoded(from: Data(junk))
        }
    }

    func testAGoodPacketAfterJunkStillArrives() {
        var assembler = FrameAssembler()
        let good = WhoopFrame(payload: [0x24, 1, 0x1A, 0])
        _ = assembler.feed([0x00, 0x13, 0x37, 0xAA])
        var found = assembler.feed(good.encoded())
        // A stray start byte may swallow one packet; the next one has to come through.
        found += assembler.feed(good.encoded())
        XCTAssertTrue(found.contains { $0.payload == good.payload })
    }
}
