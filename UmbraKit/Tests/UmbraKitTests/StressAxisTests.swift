import XCTest
@testable import UmbraKit

final class StressAxisTests: XCTestCase {
    private func points(_ minutes: [Int]) -> [StressPoint] { minutes.map { StressPoint(minuteOfDay: $0, value: 1) } }

    func testEndsAtTheLastReading() {
        let axis = StressAxis.make(points: points([0, 600, 1155]), bands: [])
        XCTAssertEqual(axis.end, 1155, "19:15, also when it's 22:41 by now")
        XCTAssertEqual(axis.labels, [0, 360, 720, 1155])
    }

    func testStartsAtTheHourOfTheFirstReading() {
        XCTAssertEqual(StressAxis.make(points: points([615, 900]), bands: []).start, 600)
    }

    func testRestCountsToo() {
        let nap = StressBands.Band(startMinute: 800, endMinute: 860, isNap: true)
        let axis = StressAxis.make(points: points([480]), bands: [nap])
        XCTAssertEqual(axis.start, 480)
        XCTAssertEqual(axis.end, 860)
    }

    func testOneReadingStillMakesAChart() {
        let axis = StressAxis.make(points: points([0]), bands: [])
        XCTAssertEqual([axis.start, axis.end], [0, 60])
        XCTAssertEqual(axis.labels, [0, 60])
        let late = StressAxis.make(points: points([1425]), bands: [])
        XCTAssertLessThan(late.start, late.end)
        XCTAssertLessThanOrEqual(late.end, 1440)
    }
}
