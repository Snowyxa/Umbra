import XCTest
@testable import UmbraKit

final class BodyTrendTests: XCTestCase {
    let calendar = TestSupport.calendar
    let now = TestSupport.date(2026, 12, 22, 9, 0)
    var today: DayKey { DayKey(now, calendar: calendar) }

    private func weighIn(_ daysAgo: Double, _ kg: Double, fat: Double? = nil, muscle: Double? = nil) -> WeighIn {
        WeighIn(date: now.addingTimeInterval(-daysAgo * 86400), weightKg: kg, composition: .init(fatPercent: fat, musclePercent: muscle))
    }

    func testSlopeOfASteadyRise() throws {
        // 0.1 kg every day = 0.7 kg a week.
        let list = (0..<15).map { weighIn(Double($0), 80 - Double($0) * 0.1) }
        let change = try XCTUnwrap(BodyTrend.weeklyChange(list, now: now))
        XCTAssertEqual(change, 0.7, accuracy: 0.0001)
        XCTAssertEqual(BodyTrend.dailyBalance(weeklyChangeKg: change), 770, accuracy: 0.01)
    }

    func testTooFewOrTooCloseWeighInsGiveNoTrend() {
        XCTAssertNil(BodyTrend.weeklyChange([weighIn(0, 80), weighIn(10, 81)], now: now))
        XCTAssertNil(BodyTrend.weeklyChange([weighIn(0, 80), weighIn(1, 81), weighIn(2, 79)], now: now))
        XCTAssertNil(BodyTrend.weeklyChange([weighIn(40, 80), weighIn(50, 81), weighIn(60, 79)], now: now), "Too long ago")
    }

    func testSlopeOfFatOnlyUsesWeighInsThatHaveIt() throws {
        let list = [weighIn(14, 80, fat: 15), weighIn(10, 80), weighIn(7, 80, fat: 14.5), weighIn(0, 80, fat: 14)]
        let change = try XCTUnwrap(BodyTrend.weeklyChange(list, now: now) { $0.composition.fatKg(weightKg: $0.weightKg) })
        XCTAssertEqual(change, -0.4, accuracy: 0.0001)
    }

    func testSmoothLineBarelyFollowsOneOddDay() throws {
        let points = BodyTrend.points([weighIn(0, 82), weighIn(1, 80), weighIn(2, 80)])
        XCTAssertEqual(points.map(\.weightKg), [80, 80, 82], "Oldest first")
        let last = try XCTUnwrap(points.last)
        XCTAssertEqual(last.smoothKg, 80 + 2 * (1 - exp(-1 / 7.0)), accuracy: 0.0001)
    }

    func testWeeksAddUpTrainingAndCompareWeight() {
        let list = [weighIn(15, 79), weighIn(8, 80), weighIn(1, 80.5), weighIn(0, 81.5)]
        let weeks = BodyTrend.weeks(list, today: today, count: 3, calendar: calendar,
                                    trainingMinutes: { _ in 30 }, meals: { $0 == self.today ? 2 : 0 })
        XCTAssertEqual(weeks.count, 3)
        XCTAssertEqual(weeks.map(\.trainingMinutes), [210, 210, 210])
        XCTAssertEqual(weeks.map(\.meals), [0, 0, 2])
        XCTAssertEqual(weeks.map(\.weightKg), [79, 80, 81])
        XCTAssertEqual(weeks.map(\.weightChange), [nil, 1, 1])
        XCTAssertEqual(weeks.last?.start, today.adding(days: -6, calendar: calendar))
    }

    func testChangeSkipsWeeksWithoutAWeighIn() {
        let weeks = BodyTrend.weeks([weighIn(15, 79), weighIn(0, 80)], today: today, count: 3, calendar: calendar,
                                    trainingMinutes: { _ in 0 }, meals: { _ in 0 })
        XCTAssertEqual(weeks.map(\.weightChange), [nil, nil, 1])
    }

    func testComparisonNeedsTwoWeeksOfEach() {
        func week(_ index: Int, _ minutes: Int, _ change: Double?) -> BodyTrend.Week {
            .init(start: today.adding(days: index * 7, calendar: calendar), trainingMinutes: minutes, meals: 0, weightChange: change)
        }
        XCTAssertNil(BodyTrend.comparison([week(0, 300, 0.2), week(1, 60, -0.1), week(2, 60, -0.3)]))
        let result = BodyTrend.comparison([week(0, 300, 0.25), week(1, 300, 0.75), week(2, 100, -0.25), week(3, 100, 0.25), week(4, 900, nil)])
        XCTAssertEqual(result, .init(busyWeeks: 0.5, lightWeeks: 0, averageMinutes: 200))
    }
}
