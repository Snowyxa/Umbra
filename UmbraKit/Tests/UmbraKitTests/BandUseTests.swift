import XCTest
@testable import UmbraKit

final class BandUseTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)
    private func hours(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }

    func testCountsLiveTimeAndDownloads() {
        var use = BandUse()
        use.live(true, at: t0)
        XCTAssertNil(use.summary(now: hours(0.5)), "Too early")
        use.live(true, at: hours(0.5))
        use.live(false, at: hours(1))
        use.live(false, at: hours(2))
        use.live(true, at: hours(48))
        use.downloaded(at: hours(48))
        XCTAssertEqual(use.liveHours(now: hours(48.5)), 1.5, accuracy: 0.001, "The running stream counts too")
        XCTAssertEqual(use.summary(now: hours(48.5)), "Live heart rate 1:30 h, 1 download in 2 days")
        XCTAssertEqual(use.summary(now: hours(20))?.hasSuffix("in 20 hours"), true)
    }

    func testChargingStartsOver() {
        var use = BandUse()
        use.live(true, at: t0)
        use.downloaded(at: t0)
        use.charged(at: hours(5))
        XCTAssertEqual(use.downloads, 0)
        XCTAssertEqual(use.liveHours(now: hours(6)), 1, accuracy: 0.001, "Still live after charging")
    }

    func testClosedWhileLive() {
        var use = BandUse()
        use.live(true, at: t0)
        use.forgetOpenStream()
        XCTAssertEqual(use.liveHours(now: hours(9)), 0)
    }
}
