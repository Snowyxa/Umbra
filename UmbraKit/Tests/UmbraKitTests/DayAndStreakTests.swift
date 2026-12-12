import XCTest
@testable import UmbraKit

final class DayKeyTests: XCTestCase {
    let calendar = TestSupport.calendar

    func testFromDateAndBack() {
        let key = DayKey(TestSupport.date(2026, 12, 12, 23, 59), calendar: calendar)
        XCTAssertEqual(key, DayKey(year: 2026, month: 12, day: 12))
        XCTAssertEqual(key.startDate(in: calendar), TestSupport.date(2026, 12, 12))
    }

    func testAddingDaysCrossesMonthAndYear() {
        let newYearsEve = DayKey(year: 2026, month: 12, day: 31)
        XCTAssertEqual(newYearsEve.adding(days: 1, calendar: calendar), DayKey(year: 2027, month: 1, day: 1))
        XCTAssertEqual(DayKey(year: 2026, month: 3, day: 1).adding(days: -1, calendar: calendar), DayKey(year: 2026, month: 2, day: 28))
    }

    func testAddingMonths() {
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 12).adding(months: 1, calendar: calendar), DayKey(year: 2027, month: 1, day: 12))
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 12).firstOfMonth, DayKey(year: 2026, month: 12, day: 1))
    }

    func testOrderingAndDescription() {
        XCTAssertLessThan(DayKey(year: 2026, month: 1, day: 31), DayKey(year: 2026, month: 2, day: 1))
        XCTAssertLessThan(DayKey(year: 2025, month: 12, day: 31), DayKey(year: 2026, month: 1, day: 1))
        XCTAssertEqual(DayKey(year: 2026, month: 3, day: 5).description, "2026-03-05")
    }

    func testCodableRoundTrip() throws {
        let key = DayKey(year: 2026, month: 12, day: 12)
        let data = try JSONEncoder().encode(key)
        XCTAssertEqual(try JSONDecoder().decode(DayKey.self, from: data), key)
    }
}

final class StreakTests: XCTestCase {
    let calendar = TestSupport.calendar

    private func days(_ numbers: [Int]) -> Set<DayKey> {
        Set(numbers.map { DayKey(year: 2026, month: 12, day: $0) })
    }

    func testStreakEndingToday() {
        XCTAssertEqual(Streak.current(trackedDays: days([8, 9, 10, 11, 12]), today: DayKey(year: 2026, month: 12, day: 12), calendar: calendar), 5)
    }

    func testStreakDoesNotResetBeforeTodayIsTracked() {
        XCTAssertEqual(Streak.current(trackedDays: days([8, 9, 10, 11, 12]), today: DayKey(year: 2026, month: 12, day: 13), calendar: calendar), 5)
    }

    func testStreakBreaksAfterAMissedDay() {
        XCTAssertEqual(Streak.current(trackedDays: days([8, 9, 10, 11, 12]), today: DayKey(year: 2026, month: 12, day: 14), calendar: calendar), 0)
        XCTAssertEqual(Streak.current(trackedDays: days([1, 2, 3, 5, 6]), today: DayKey(year: 2026, month: 12, day: 6), calendar: calendar), 2)
    }

    func testNoDataMeansNoStreak() {
        XCTAssertEqual(Streak.current(trackedDays: [], today: DayKey(year: 2026, month: 12, day: 6), calendar: calendar), 0)
    }

    func testLongestStreak() {
        XCTAssertEqual(Streak.longest(trackedDays: days([1, 2, 3, 5, 6, 10, 11, 12, 13]), calendar: calendar), 4)
        XCTAssertEqual(Streak.longest(trackedDays: [], calendar: calendar), 0)
    }

    func testStreakAcrossNewYear() {
        let tracked: Set<DayKey> = [DayKey(year: 2026, month: 12, day: 31), DayKey(year: 2027, month: 1, day: 1)]
        XCTAssertEqual(Streak.current(trackedDays: tracked, today: DayKey(year: 2027, month: 1, day: 1), calendar: calendar), 2)
    }
}
