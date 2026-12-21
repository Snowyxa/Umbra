import XCTest
@testable import UmbraKit

final class RawArchiveTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

    func testRecordsSurviveARoundTrip() {
        let records = [
            RawArchive.Record(time: t0, channel: .data, bytes: [0xAA, 0x01, 0x02]),
            RawArchive.Record(time: t0.addingTimeInterval(1.234), channel: .sent, bytes: []),
            RawArchive.Record(time: t0.addingTimeInterval(2), channel: .standardHeartRate, bytes: Array(repeating: 7, count: 300))
        ]
        let file = RawArchive.header + records.flatMap(RawArchive.encode)
        XCTAssertEqual(RawArchive.decode(file), records)
    }

    func testACutOffTailKeepsEveryWholeRecord() {
        let one = RawArchive.Record(time: t0, channel: .events, bytes: [1, 2, 3])
        let two = RawArchive.Record(time: t0.addingTimeInterval(1), channel: .events, bytes: [4, 5, 6, 7])
        let file = RawArchive.header + RawArchive.encode(one) + RawArchive.encode(two).dropLast(2)
        XCTAssertEqual(RawArchive.decode(file), [one])
    }

    func testChannelsMatchTheBandCharacteristics() {
        XCTAssertEqual(RawArchive.Channel.forCharacteristic("fd4b0005-cce1-4033-93ce-002d5875f58a"), .data)
        XCTAssertEqual(RawArchive.Channel.forCharacteristic("2A37"), .standardHeartRate)
        XCTAssertEqual(RawArchive.Channel.forCharacteristic("1234"), .other)
    }

    func testReplayRebuildsLiveAndStoredHeartRate() {
        // Live compact packet: heart rate 61 with one 980 ms gap, split over two BLE notifications.
        var live: [UInt8] = [0x28, 0, 0, 0, 0, 0, 0, 0, 61, 1, 0xD4, 0x03]
        live += Array(repeating: 0, count: 4)
        let liveBytes = WhoopFrame(payload: live).encoded()
        // Stored history record from earlier, with the band's own time.
        let storedTime = t0.addingTimeInterval(-3600)
        let seconds = UInt32(storedTime.timeIntervalSince1970)
        var stored: [UInt8] = [0x2F, 0x12, 0x80, 1, 0, 0, 0]
        stored += [UInt8(seconds & 0xFF), UInt8((seconds >> 8) & 0xFF), UInt8((seconds >> 16) & 0xFF), UInt8(seconds >> 24)]
        stored += [0, 0, 0, 52, 1, 0x10, 0x04]
        stored += Array(repeating: 0, count: 116 - stored.count)

        let records = [
            RawArchive.Record(time: t0, channel: .data, bytes: Array(liveBytes.prefix(6))),
            RawArchive.Record(time: t0.addingTimeInterval(0.05), channel: .data, bytes: Array(liveBytes.dropFirst(6))),
            RawArchive.Record(time: t0.addingTimeInterval(1), channel: .data, bytes: WhoopFrame(payload: stored).encoded()),
            RawArchive.Record(time: t0.addingTimeInterval(2), channel: .sent, bytes: [0xAA])
        ]
        let readings = RawArchive.heartReadings(from: records, now: t0.addingTimeInterval(60))
        XCTAssertEqual(readings.count, 2)
        XCTAssertEqual(readings.first?.bpm, 52)
        XCTAssertEqual(readings.first?.rrMs, [1040])
        XCTAssertEqual(readings.first.map { Int($0.time.timeIntervalSince1970) }, Int(seconds))
        XCTAssertEqual(readings.last?.bpm, 61)
        XCTAssertEqual(readings.last?.rrMs, [980])
    }
}
