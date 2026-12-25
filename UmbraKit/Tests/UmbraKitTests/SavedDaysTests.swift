import XCTest
@testable import UmbraKit

final class SavedDaysTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private let now = TestSupport.date(2026, 12, 23, 22)

    private func day(_ number: Int) -> DayKey { DayKey(year: 2026, month: 12, day: number) }

    private func summaries(_ days: ClosedRange<Int>) -> [DayKey: DaySummary?] {
        Dictionary(uniqueKeysWithValues: days.map { (day($0), DaySummary(day: day($0), recovery: Double($0) + 0.1)) })
    }

    private func saved(_ days: ClosedRange<Int> = 18...23, changedFrom: DayKey? = nil) -> SavedDays {
        SavedDays(context: "a", summaries: summaries(days), recorded: Set(days.map(day)), changedFrom: changedFrom,
                  now: now, calendar: calendar, stamp: { "\($0)" })
    }

    private func valid(_ saved: SavedDays, context: String = "a", recorded: ClosedRange<Int> = 18...23, changed: Int? = nil) -> [Int] {
        saved.valid(context: context, recorded: Set(recorded.map(day)), now: now, calendar: calendar) {
            $0.day == changed ? "new" : "\($0)"
        }.map(\.day.day)
    }

    func testKeepsFinishedDaysButNotTodayAndYesterday() {
        XCTAssertEqual(valid(saved()), [18, 19, 20, 21])
    }

    func testAChangedDayAlsoDropsTheDaysAfterIt() {
        XCTAssertEqual(valid(saved(), changed: 20), [18, 19])
    }

    func testAnotherVersionOrProfileStartsOver() {
        XCTAssertEqual(valid(saved(), context: "b"), [])
    }

    func testANewlyDownloadedDayDropsTheDaysAfterIt() {
        var some = summaries(18...21)
        some[day(20)] = nil
        let holes = SavedDays(context: "a", summaries: some, recorded: [day(18), day(19), day(21)], now: now, calendar: calendar, stamp: { "\($0)" })
        XCTAssertEqual(valid(holes), [18, 19])
    }

    func testADayThatChangedWhileOpenIsWorkedOutAgainNextTime() {
        XCTAssertEqual(valid(saved(changedFrom: day(21))), [18, 19])
    }

    func testSurvivesTheDiskAndRemembersDaysWithoutNumbers() throws {
        var some = summaries(18...21)
        some[day(19)] = .some(nil)
        let before = SavedDays(context: "a", summaries: some, recorded: Set((18...21).map(day)), now: now, calendar: calendar, stamp: { "\($0)" })
        let after = try JSONDecoder().decode(SavedDays.self, from: JSONEncoder().encode(before))
        XCTAssertEqual(after, before)
        XCTAssertEqual(valid(after), [18, 19, 20, 21])
    }

    func testKeepsAsManyDaysAsUmbraAgeNeedsAtMost() {
        let days = (2...(SavedDays.maximumDays + 20)).map { day(23).adding(days: -$0, calendar: calendar) }
        let all: [DayKey: DaySummary?] = Dictionary(uniqueKeysWithValues: days.map { ($0, DaySummary(day: $0)) })
        let saved = SavedDays(context: "a", summaries: all, recorded: Set(days), now: now, calendar: calendar, stamp: { "\($0)" })
        XCTAssertEqual(saved.entries.count, SavedDays.maximumDays)
        XCTAssertEqual(saved.entries.last?.day, day(21))
    }

    func testStampFollowsYourOwnActivities() {
        func stamp(_ log: ActivityLog) -> String { SavedDays.stamp(of: log, around: day(20), calendar: calendar) }
        let tennis = ActivitySummary(id: "t", kind: .tennis, start: TestSupport.date(2026, 12, 20, 18), end: TestSupport.date(2026, 12, 20, 19),
                                     strain: 10, averageHeartRate: 140, maxHeartRate: 170, calories: 500, wasAutoDetected: false)
        var log = ActivityLog(manual: [tennis])
        XCTAssertNotEqual(stamp(log), stamp(ActivityLog()))
        XCTAssertEqual(SavedDays.stamp(of: log, around: day(10), calendar: calendar), SavedDays.stamp(of: ActivityLog(), around: day(10), calendar: calendar))
        let before = stamp(log)
        log.manual[0].end = TestSupport.date(2026, 12, 20, 20)
        XCTAssertNotEqual(stamp(log), before)
    }
}
