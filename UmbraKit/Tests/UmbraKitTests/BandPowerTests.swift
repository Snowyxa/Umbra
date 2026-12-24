import XCTest
@testable import UmbraKit

final class BandPowerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_766_000_000)

    private func needed(isOpen: Bool = false, downloaded: Bool = true, storedAgo: TimeInterval? = 60) -> Bool {
        BandPower.needsLiveStream(isOpen: isOpen, downloaded: downloaded,
                                  newestStored: storedAgo.map { now.addingTimeInterval(-$0) }, now: now)
    }

    func testLiveStreamIsOffInTheBackground() {
        XCTAssertFalse(needed())
        XCTAssertTrue(needed(isOpen: true), "On screen it's always live")
    }

    func testLiveStreamStaysOnWhenTheMemoryIsNoSafetyNet() {
        XCTAssertTrue(needed(downloaded: false), "Downloads fail or the band is locked")
        XCTAssertTrue(needed(storedAgo: nil), "Nothing ever came out of the memory")
        XCTAssertTrue(needed(storedAgo: 3600), "The band stopped recording")
    }

    func testDownloadEveryHalfHour() {
        XCTAssertTrue(BandPower.isDownloadDue(lastStart: nil, now: now))
        XCTAssertFalse(BandPower.isDownloadDue(lastStart: now.addingTimeInterval(-29 * 60), now: now))
        XCTAssertTrue(BandPower.isDownloadDue(lastStart: now.addingTimeInterval(-30 * 60), now: now))
    }

    func testOldChargerEventsAreRecognised() {
        func charger(at time: Date) -> WhoopFrame {
            let seconds = UInt32(time.timeIntervalSince1970)
            var payload = [UInt8](repeating: 0, count: 12)
            payload[0] = 0x30
            payload[2] = 7
            for i in 0..<4 { payload[4 + i] = UInt8(truncatingIfNeeded: seconds >> (8 * UInt32(i))) }
            return WhoopFrame(payload: payload)
        }
        XCTAssertTrue(BatteryDecoder.isFromMemory(charger(at: now.addingTimeInterval(-3600)), now: now))
        XCTAssertFalse(BatteryDecoder.isFromMemory(charger(at: now.addingTimeInterval(-5)), now: now))
    }
}
