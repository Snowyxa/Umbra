import XCTest
@testable import UmbraKit

final class BatteryLogTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { TestSupport.date(2026, 12, day, hour, minute) }

    private func log() -> BatteryLog {
        var log = BatteryLog()
        log.launched(version: "0.1.230")
        return log
    }

    func testDropPerDay() throws {
        var log = log()
        log.battery(percent: 90, isCharging: false, at: at(10, 0), calendar: calendar)
        log.battery(percent: 88, isCharging: false, at: at(10, 6), calendar: calendar)
        log.battery(percent: 86, isCharging: false, at: at(10, 12), calendar: calendar)
        let day = try XCTUnwrap(log.days["2026-12-10"])
        XCTAssertEqual(day.drop, 4, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(day.dropPerDay), 8, accuracy: 0.001)
        XCTAssertEqual(day.version, "0.1.230")
    }

    func testABandThatWasAwayIsSpreadOverTheDays() throws {
        var log = log()
        log.battery(percent: 80, isCharging: false, at: at(10, 12), calendar: calendar)
        log.battery(percent: 68, isCharging: false, at: at(12, 12), calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-10"]).drop, 3, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-11"]).drop, 6, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-12"]).drop, 3, accuracy: 0.001)
    }

    func testChargingIsNotCounted() throws {
        var log = log()
        log.battery(percent: 20, isCharging: false, at: at(10, 8), calendar: calendar)
        log.battery(percent: 20, isCharging: true, at: at(10, 9), calendar: calendar)
        log.battery(percent: 95, isCharging: true, at: at(10, 10), calendar: calendar)
        log.battery(percent: 95, isCharging: false, at: at(10, 11), calendar: calendar)
        log.battery(percent: 94, isCharging: false, at: at(10, 14), calendar: calendar)
        let day = try XCTUnwrap(log.days["2026-12-10"])
        XCTAssertTrue(day.wasCharged)
        XCTAssertEqual(day.drop, 1, accuracy: 0.001)
        XCTAssertEqual(day.measured, 3 * 3600)
        XCTAssertNil(day.dropPerDay, "Too short to say")
    }

    func testChargedWhileAway() throws {
        var log = log()
        log.battery(percent: 30, isCharging: false, at: at(10, 8), calendar: calendar)
        log.battery(percent: 90, isCharging: false, at: at(10, 20), calendar: calendar)
        let day = try XCTUnwrap(log.days["2026-12-10"])
        XCTAssertTrue(day.wasCharged)
        XCTAssertEqual(day.measured, 0)
    }

    func testRoundingUpIsNotADropLater() throws {
        var log = log()
        for (minute, percent) in [73.4, 73, 73.4, 74, 73, 73.3].enumerated() {
            log.battery(percent: percent, isCharging: false, at: at(10, 8, minute), calendar: calendar)
        }
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-10"]).drop, 0.4, accuracy: 0.001)
    }

    func testLiveAndBroadcastAreCutAtMidnight() throws {
        var log = log()
        log.broadcast(true, at: at(10, 22), calendar: calendar)
        log.live(true, at: at(10, 23), calendar: calendar)
        log.live(true, at: at(10, 23, 30), calendar: calendar)
        log.live(false, at: at(11, 2), calendar: calendar)
        log.broadcast(false, at: at(11, 3), calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-10"]).live, 3600)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-11"]).live, 2 * 3600)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-10"]).broadcast, 2 * 3600)
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-11"]).broadcast, 3 * 3600)
    }

    func testAfterARestartOnlyTheBroadcastCarriesOn() throws {
        var log = log()
        log.live(true, at: at(10, 8), calendar: calendar)
        log.broadcast(true, at: at(10, 8), calendar: calendar)
        log.battery(percent: 60, isCharging: false, at: at(10, 9), calendar: calendar)
        var restored = try JSONDecoder().decode(BatteryLog.self, from: JSONEncoder().encode(log))
        restored.launched(version: "0.1.231")
        restored.battery(percent: 59, isCharging: false, at: at(10, 12), calendar: calendar)
        let day = try XCTUnwrap(restored.days["2026-12-10"])
        XCTAssertEqual(day.live, 3600)
        XCTAssertEqual(day.broadcast, 4 * 3600)
        XCTAssertEqual(day.version, "0.1.231")
    }

    func testAverageOverAllDays() throws {
        var log = log()
        XCTAssertNil(log.average)
        // 8% in 24 hours, a charge, then 4% in 24 hours: 12% in two days.
        log.battery(percent: 60, isCharging: false, at: at(10, 0), calendar: calendar)
        log.battery(percent: 59, isCharging: false, at: at(10, 3), calendar: calendar)
        XCTAssertNil(log.average, "Too little to say")
        log.battery(percent: 52, isCharging: false, at: at(11, 0), calendar: calendar)
        log.battery(percent: 100, isCharging: true, at: at(11, 2), calendar: calendar)
        log.battery(percent: 100, isCharging: false, at: at(11, 3), calendar: calendar)
        log.battery(percent: 96, isCharging: false, at: at(12, 3), calendar: calendar)
        let average = try XCTUnwrap(log.average)
        XCTAssertEqual(average.days, 100 / 6, accuracy: 0.01)
        XCTAssertEqual(average.measuredDays, 2, accuracy: 0.01)
        XCTAssertEqual(log.dropPerDay(last: 14).map(\.day), ["2026-12-10", "2026-12-11"], "Three hours on the 12th say nothing")
        XCTAssertEqual(log.dropPerDay(last: 1).map(\.day), ["2026-12-11"])
    }

    func testTable() {
        var log = log()
        log.connected(at: at(9, 23), calendar: calendar)
        log.battery(percent: 90, isCharging: false, at: at(10, 0), calendar: calendar)
        log.live(true, at: at(10, 1), calendar: calendar)
        log.live(false, at: at(10, 2, 30), calendar: calendar)
        log.downloaded(at: at(10, 3), calendar: calendar)
        log.battery(percent: 87, isCharging: false, at: at(10, 12), calendar: calendar)
        XCTAssertEqual(log.csv, """
        day,app,drop_percent,hours_measured,percent_per_day,live_hours,broadcast_hours,downloads,connections,charged
        2026-12-09,0.1.230,0.0,0.0,,0.0,0.0,0,1,no
        2026-12-10,0.1.230,3.0,12.0,6.0,1.5,0.0,1,0,no

        """)
    }

    func testKeepsThreeMonths() {
        var log = log()
        for day in 0..<200 { log.downloaded(at: at(1, 12).addingTimeInterval(Double(day) * 86_400), calendar: calendar) }
        XCTAssertEqual(log.days.count, 90)
        XCTAssertNil(log.days["2026-12-01"])
    }

    func testAnotherBandAndAWrongClock() {
        var log = log()
        log.battery(percent: 90, isCharging: false, at: at(10, 0), calendar: calendar)
        log.forgetBand()
        log.battery(percent: 40, isCharging: false, at: at(10, 8), calendar: calendar)
        log.battery(percent: 39, isCharging: false, at: at(9, 8), calendar: calendar)
        XCTAssertTrue(log.days.values.allSatisfy { $0.drop == 0 })
    }
}
