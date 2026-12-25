import XCTest
@testable import UmbraKit

final class BandPowerTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_766_000_000)

    private func needed(isWatched: Bool = false, memoryWorks: Bool = true, download: BandPower.Download = .complete, storedAgo: TimeInterval? = 60) -> Bool {
        BandPower.needsLiveStream(isWatched: isWatched, memoryWorks: memoryWorks, download: download,
                                  newestStored: storedAgo.map { now.addingTimeInterval(-$0) }, now: now)
    }

    func testLiveStreamIsOffInTheBackground() {
        XCTAssertFalse(needed())
        XCTAssertTrue(needed(isWatched: true), "A page that shows it always gets it")
        XCTAssertTrue(needed(isWatched: true, download: .pending))
    }

    func testLiveStreamStaysOnWhenTheMemoryIsNoSafetyNet() {
        XCTAssertTrue(needed(memoryWorks: false), "The band is locked, or never tried")
        XCTAssertTrue(needed(memoryWorks: false, download: .pending))
        XCTAssertTrue(needed(download: .failed(3)), "Downloads keep failing")
        XCTAssertTrue(needed(storedAgo: nil), "Nothing ever came out of the memory")
        XCTAssertTrue(needed(storedAgo: 3600), "The band stopped recording")
    }

    func testComingBackIntoRangeDoesNotGoLive() {
        XCTAssertFalse(needed(download: .pending, storedAgo: nil), "The band still has everything")
        XCTAssertFalse(needed(download: .failed(1)), "One hiccup is tried again first")
    }

    func testDownloadRhythm() {
        func due(_ minutes: Double, open: Bool = true, battery: Double? = 80, charging: Bool = false) -> Bool {
            BandPower.isDownloadDue(lastStart: now.addingTimeInterval(-minutes * 60), now: now, isOpen: open, batteryPercent: battery, isCharging: charging)
        }
        XCTAssertTrue(BandPower.isDownloadDue(lastStart: nil, now: now, isOpen: false))
        XCTAssertFalse(due(14))
        XCTAssertTrue(due(15))
        XCTAssertTrue(due(15, battery: nil))
        XCTAssertFalse(due(59, battery: 20), "A nearly empty band is left alone longer")
        XCTAssertTrue(due(60, battery: 20))
        XCTAssertTrue(due(15, battery: 20, charging: true))
        XCTAssertFalse(due(29, open: false), "In the background half as often")
        XCTAssertTrue(due(30, open: false))
        XCTAssertFalse(due(59, open: false, battery: 20))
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
