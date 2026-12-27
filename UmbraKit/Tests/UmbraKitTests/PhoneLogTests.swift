import XCTest
@testable import UmbraKit

final class PhoneLogTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date { TestSupport.date(2026, 12, day, hour, minute) }

    private func log() -> PhoneLog {
        var log = PhoneLog()
        log.launched(version: "0.1.270")
        return log
    }

    func testTimeAndWorkGoWhereTheyBelong() throws {
        var log = log()
        log.measure(.init(work: 2, bytes: 100, memory: 80), isOpen: true, aiIsAwake: false, at: at(10, 9), calendar: calendar)
        log.measure(.init(work: 5, bytes: 1_100, memory: 90), isOpen: false, aiIsAwake: false, at: at(10, 9, 10), calendar: calendar)
        log.measure(.init(work: 6, bytes: 5_100, memory: 40), isOpen: false, aiIsAwake: false, at: at(10, 11), calendar: calendar)
        let day = try XCTUnwrap(log.days["2026-12-10"])
        XCTAssertEqual(day.open, 600)
        XCTAssertEqual(day.workOpen, 5, "Starting up counts too")
        XCTAssertEqual(day.workClosed, 1)
        XCTAssertEqual(day.bytes, 5_100)
        XCTAssertEqual(day.memoryOpen, 80)
        XCTAssertEqual(day.memoryClosed, 40, "Not the 90 of the moment it closed")
        XCTAssertEqual(day.version, "0.1.270")
    }

    func testTheCoachIsOnlyCountedWhileItIsAwake() throws {
        var log = log()
        for (minute, awake) in [(0, false), (5, true), (8, false), (20, false)] {
            log.measure(.init(work: 0, bytes: 0, memory: 50), isOpen: true, aiIsAwake: awake, at: at(10, 9, minute), calendar: calendar)
        }
        XCTAssertEqual(try XCTUnwrap(log.days["2026-12-10"]).ai, 180)
    }

    func testARestartStartsCountingAgain() throws {
        var log = log()
        log.measure(.init(work: 50, bytes: 9_000, memory: 50), isOpen: true, aiIsAwake: true, at: at(10, 9), calendar: calendar)
        var restored = try JSONDecoder().decode(PhoneLog.self, from: JSONEncoder().encode(log))
        restored.launched(version: "0.1.271")
        restored.measure(.init(work: 3, bytes: 10, memory: 50), isOpen: false, aiIsAwake: false, at: at(10, 12), calendar: calendar)
        let day = try XCTUnwrap(restored.days["2026-12-10"])
        XCTAssertEqual(day.workOpen, 50)
        XCTAssertEqual(day.workClosed, 3)
        XCTAssertEqual(day.bytes, 9_010)
        XCTAssertEqual(day.open, 0, "Nobody knows when Umbra stopped")
        XCTAssertEqual(day.ai, 0)
    }

    func testAChangedClock() throws {
        var log = log()
        log.measure(.init(work: 1, bytes: 0, memory: 50), isOpen: true, aiIsAwake: false, at: at(10, 9), calendar: calendar)
        log.measure(.init(work: 1, bytes: 0, memory: 50), isOpen: true, aiIsAwake: false, at: at(9, 9), calendar: calendar)
        log.measure(.init(work: 1, bytes: 0, memory: 50), isOpen: true, aiIsAwake: false, at: at(12, 9), calendar: calendar)
        XCTAssertTrue(log.days.values.allSatisfy { $0.open == 0 })
    }

    func testTable() {
        var log = log()
        log.measure(.init(work: 1.5, bytes: 2_500_000, memory: 71.26), isOpen: true, aiIsAwake: false, at: at(10, 9), calendar: calendar)
        log.downloaded(seconds: 12, whileListening: true, at: at(10, 9), calendar: calendar)
        log.downloaded(seconds: 8, whileListening: false, at: at(10, 10), calendar: calendar)
        XCTAssertEqual(log.csv, """
        day,app,open_minutes,processor_open_seconds,processor_background_seconds,memory_open_mb,memory_background_mb,bluetooth_mb,downloads,download_seconds,downloads_while_listening,coach_ai_minutes
        2026-12-10,0.1.270,0.0,1.5,0.0,71.3,0.0,2.5,2,20.0,1,0.0

        """)
    }

    func testANormalDay() throws {
        var log = log()
        XCTAssertNil(log.week(endingOn: DayKey(at(10, 9), calendar: calendar), calendar: calendar))
        for (day, count) in [(1, 40), (9, 4), (10, 2)] {
            for _ in 0..<count { log.downloaded(seconds: 10, whileListening: false, at: at(day, 9), calendar: calendar) }
        }
        let week = try XCTUnwrap(log.week(endingOn: DayKey(at(10, 9), calendar: calendar), calendar: calendar))
        XCTAssertEqual(week.downloads, 3, "The 1st is too long ago, and days without Umbra don't count")
        XCTAssertEqual(week.downloading, 30)
    }

    func testKeepsThreeMonths() {
        var log = log()
        for day in 0..<200 {
            log.downloaded(seconds: 1, whileListening: false, at: at(1, 12).addingTimeInterval(Double(day) * 86_400), calendar: calendar)
        }
        XCTAssertEqual(log.days.count, 90)
    }
}
