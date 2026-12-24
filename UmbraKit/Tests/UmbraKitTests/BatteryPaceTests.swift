import XCTest
@testable import UmbraKit

final class BatteryPaceTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_766_000_000)
    private func hours(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }

    func testFourteenDays() throws {
        var pace = BatteryPace()
        pace.add(percent: 90, isCharging: false, at: t0)
        pace.add(percent: 83, isCharging: false, at: hours(23.52))
        XCTAssertEqual(try XCTUnwrap(pace.daysPerCharge), 14, accuracy: 0.01)
    }

    func testSaysNothingTooEarly() {
        var pace = BatteryPace()
        XCTAssertNil(pace.daysPerCharge)
        pace.add(percent: 90, isCharging: false, at: t0)
        pace.add(percent: 85, isCharging: false, at: hours(2))
        XCTAssertNil(pace.daysPerCharge, "Too short")
        var slow = BatteryPace()
        slow.add(percent: 90, isCharging: false, at: t0)
        slow.add(percent: 89, isCharging: false, at: hours(20))
        XCTAssertNil(slow.daysPerCharge, "Only one percent")
    }

    func testChargingStartsOver() {
        var pace = BatteryPace()
        pace.add(percent: 50, isCharging: false, at: t0)
        pace.add(percent: 40, isCharging: false, at: hours(24))
        XCTAssertNotNil(pace.daysPerCharge)
        var unseen = pace
        pace.add(percent: 41, isCharging: true, at: hours(25))
        XCTAssertNil(pace.daysPerCharge)
        unseen.add(percent: 95, isCharging: false, at: hours(30))
        XCTAssertNil(unseen.daysPerCharge, "Charged while Umbra wasn't connected")
    }

    func testRoundingIsNotCharging() {
        var pace = BatteryPace()
        pace.add(percent: 80, isCharging: false, at: t0)
        pace.add(percent: 73.4, isCharging: false, at: hours(24))
        pace.add(percent: 74, isCharging: false, at: hours(24.1))
        XCTAssertNotNil(pace.daysPerCharge)
    }
}
