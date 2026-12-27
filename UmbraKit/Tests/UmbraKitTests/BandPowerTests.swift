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
        func due(_ minutes: Double, open: Bool = true, battery: Double? = 80, charging: Bool = false, music: Bool = false) -> Bool {
            BandPower.isDownloadDue(last: now.addingTimeInterval(-minutes * 60), now: now, isOpen: open, batteryPercent: battery,
                                    isCharging: charging, isListening: music)
        }
        XCTAssertTrue(BandPower.isDownloadDue(last: nil, now: now, isOpen: false))
        XCTAssertFalse(due(14))
        XCTAssertTrue(due(15))
        XCTAssertTrue(due(15, battery: nil))
        XCTAssertFalse(due(59, battery: 20), "A nearly empty band is left alone longer")
        XCTAssertTrue(due(60, battery: 20))
        XCTAssertTrue(due(15, battery: 20, charging: true))
        XCTAssertFalse(due(59, open: false), "In the background once an hour")
        XCTAssertTrue(due(60, open: false))
        XCTAssertFalse(due(89, open: false, music: true), "Music goes first")
        XCTAssertTrue(due(90, open: false, music: true), "But the data doesn't wait forever")
        XCTAssertTrue(due(15, music: true), "You're looking at it")
        XCTAssertTrue(due(-5), "The phone's clock was changed")
        XCTAssertFalse(due(59, open: false, battery: 20))
    }

    func testNeverAsksAboutMusicWhenNothingIsDue() {
        var asked = 0
        func listening() -> Bool { asked += 1; return true }
        XCTAssertFalse(BandPower.isDownloadDue(last: now.addingTimeInterval(-600), now: now, isOpen: false, isListening: listening()))
        XCTAssertEqual(asked, 0)
    }

    func testOpeningUmbra() {
        func due(_ seconds: Double, music: Bool = false) -> Bool {
            BandPower.isOpenDownloadDue(last: now.addingTimeInterval(-seconds), now: now, isListening: music)
        }
        XCTAssertTrue(BandPower.isOpenDownloadDue(last: nil, now: now))
        XCTAssertFalse(due(90))
        XCTAssertTrue(due(91))
        XCTAssertFalse(due(300, music: true))
        XCTAssertTrue(due(301, music: true))
    }

    func testListeningStaysWellUnderTheNoDataNotice() {
        // Umbra may miss a turn and still be in time (`NoticeCenter` warns after 3 hours).
        XCTAssertLessThanOrEqual(BandPower.listeningInterval, 90 * 60)
        XCTAssertGreaterThan(BandPower.listeningInterval, BandPower.backgroundInterval)
    }

    func testBreather() {
        XCTAssertEqual(BandPower.breather(after: 0.2), 0.2, "As long as the band just talked")
        XCTAssertEqual(BandPower.breather(after: 0), 0.05)
        XCTAssertEqual(BandPower.breather(after: 8), 0.4, "A slow band doesn't get slower")
        XCTAssertEqual(BandPower.breather(after: -3), 0.05)
    }

    func testReconnectingSlowsDown() {
        XCTAssertEqual((0...6).map { BandPower.reconnectDelay(failures: $0) }, [0, 2, 5, 15, 60, 60, 60])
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
