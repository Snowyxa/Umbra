import XCTest
@testable import UmbraKit

final class CardioPlanTests: XCTestCase {
    func plan(values: [Double] = [60, 61, 60, 66], week: [[Int]] = [], today: [Int]? = nil, yesterday: [Int]? = nil,
              recovery: Double? = 70, tomorrow: String? = nil) -> CardioPlan {
        CardioPlan.make(recentValues: values, age: 24, sex: .male, maxHeartRate: 190, weekZones: week, todayZones: today,
                        yesterdayZones: yesterday, recovery: recovery, sportTomorrow: tomorrow)
    }

    func testValueIsSteadyAndComparedWithYourAge() {
        XCTAssertEqual(plan(values: [60, 60, 61, 60, 75]).value, 60, "One odd day doesn't move it")
        XCTAssertNil(plan(values: []).value)
        XCTAssertEqual(plan().average, 48)
    }

    func testHeartRatesAreYours() {
        XCTAssertEqual(plan().steps.map(\.title), ["Warm up", "Hard", "Easy", "Cool down"])
        XCTAssertEqual(plan().steps[1].heartRate, 171...181)
        XCTAssertEqual(CardioPlan.sessionMinutes, 40)
    }

    func testCountsThisWeek() {
        let week = [[30, 20, 10, 5, 12], [10, 5, 0, 0, 0]]
        XCTAssertEqual(plan(week: week).hardMinutes, 12)
        XCTAssertEqual(plan(week: week).easyMinutes, 35)
    }

    func testKeepsHardDaysApart() {
        XCTAssertTrue(plan().isGoodDay)
        XCTAssertTrue(plan(recovery: nil).isGoodDay)
        XCTAssertFalse(plan(today: [0, 0, 0, 0, 9]).isGoodDay)
        XCTAssertFalse(plan(yesterday: [0, 0, 0, 0, 9]).isGoodDay)
        XCTAssertFalse(plan(recovery: 20).isGoodDay)
        XCTAssertFalse(plan(tomorrow: "Tennis").isGoodDay)
        XCTAssertTrue(plan(tomorrow: "Tennis").today.contains("Tennis"))
    }

    func testTwelveMinuteRun() {
        XCTAssertEqual(CardioPlan.cooper(metres: 2600), 47)
        XCTAssertEqual(CardioPlan.cooper(metres: 3000), 56)
        XCTAssertEqual(CardioPlan.cooper(metres: 0), 0)
    }
}
