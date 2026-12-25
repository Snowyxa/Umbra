import XCTest
@testable import UmbraKit

final class SleepScoreTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private let day = DayKey(year: 2026, month: 12, day: 24)

    private func night(_ daysAgo: Int, slept: Double?, strain: Double? = nil) -> DaySummary {
        DaySummary(day: day.adding(days: -daysAgo, calendar: calendar), dayStrain: strain, sleepHours: slept)
    }

    private func need(_ history: [DaySummary]) -> SleepNeed {
        SleepNeed.forNight(wakingOn: day, baseline: 8, history: history, calendar: calendar)
    }

    // MARK: Need

    func testANormalWeekNeedsTheBaseline() {
        XCTAssertEqual(need([]).total, 8)
        XCTAssertEqual(need((1...7).map { night($0, slept: 8, strain: 10) }).total, 8)
    }

    func testAShortNightAndAHardDayAdd() {
        // 4.5 hours slept = 3.5 short, half of it tonight. Strain 16 = 6 points × 5 minutes.
        let need = need([night(1, slept: 4.5, strain: 16)])
        XCTAssertEqual(need.debt, 1.75, accuracy: 1e-9)
        XCTAssertEqual(need.strain, 0.5, accuracy: 1e-9)
        XCTAssertEqual(need.total, 10.25, accuracy: 1e-9)
    }

    func testDebtFadesIsPaidOffAndHasALimit() {
        XCTAssertEqual(need([night(2, slept: 4), night(1, slept: 8)]).debt, 1, accuracy: 1e-9)
        XCTAssertEqual(need([night(2, slept: 4), night(1, slept: 10)]).debt, 0, "The long night paid it off")
        XCTAssertEqual(need([night(2, slept: 4)]).debt, 1, accuracy: 1e-9, "A night without data only lets it fade")
        XCTAssertEqual(need((1...7).map { night($0, slept: 2) }).debt, SleepNeed.maximumDebt)
        XCTAssertLessThan(need((1...7).map { night($0, slept: 7.5) }).debt, 0.5, "A steady 7.5 hours doesn't pile up")
    }

    func testOnlyEarlierRealDaysCount() {
        var demo = night(1, slept: 2)
        demo.isDemo = true
        XCTAssertEqual(need([demo, night(0, slept: 2), night(-1, slept: 2), night(9, slept: 2)]).total, 8)
    }

    // MARK: Score

    func testHoursCarryTheScore() {
        XCTAssertEqual(SleepScore.performance(sleptHours: 8, needHours: 8, efficiency: 95, consistency: 85), 100)
        XCTAssertEqual(SleepScore.performance(sleptHours: 9, needHours: 8, efficiency: nil, consistency: nil), 100)
        // A WHOOP member's night: 4:51 of 9:33 scored 51%.
        XCTAssertEqual(SleepScore.performance(sleptHours: 4.85, needHours: 9.55, efficiency: nil, consistency: nil), 51)
    }

    func testRestlessAndIrregularTakeOffTenPercentAtMost() {
        XCTAssertEqual(SleepScore.performance(sleptHours: 8, needHours: 8, efficiency: 80, consistency: nil), 95)
        XCTAssertEqual(SleepScore.performance(sleptHours: 8, needHours: 8, efficiency: 95, consistency: 60), 95)
        XCTAssertEqual(SleepScore.performance(sleptHours: 8, needHours: 8, efficiency: 30, consistency: 0), 81)
    }

    // MARK: Consistency

    private func slept(_ daysAgo: Int, from: Double, to: Double) -> DaySummary {
        let key = day.adding(days: -daysAgo, calendar: calendar)
        let midnight = key.startDate(in: calendar)
        let bed = midnight.addingTimeInterval(from * 3600), wake = midnight.addingTimeInterval(to * 3600)
        let minutes = Int((to - from) * 60)
        return DaySummary(day: key, sleep: SleepDetail(bedtime: bed, wakeTime: wake, inBedMinutes: minutes, asleepMinutes: minutes,
                                                       latencyMinutes: 0, awakeMinutes: 0, disturbances: 0))
    }

    func testOneShiftedNight() {
        // Two pairs share 7 of 9 hours, one pair is the same: (0.778 + 0.778 + 1) / 3.
        let days = [slept(0, from: 0, to: 8), slept(1, from: -1, to: 7), slept(2, from: -1, to: 7)]
        XCTAssertEqual(SleepConsistency.score(days, calendar: calendar), 85)
    }

    func testNightsWithoutOverlapAndTooFewNights() {
        let days = [slept(0, from: -4, to: 2), slept(1, from: 3, to: 8), slept(2, from: 9, to: 14)]
        XCTAssertEqual(SleepConsistency.score(days, calendar: calendar), 0)
        XCTAssertNil(SleepConsistency.score(Array(days.prefix(2)), calendar: calendar))
    }

    /// To bed at 23:00 and up at 07:00 every day, also in the night summer time starts or ends.
    func testTheSameClockTimesStayTheSameWhenTheClockChanges() {
        var brussels = calendar
        brussels.timeZone = TimeZone(identifier: "Europe/Brussels")!
        for change in [DayKey(year: 2026, month: 3, day: 29), DayKey(year: 2026, month: 10, day: 25)] {
            let days = (-1...2).map { offset -> DaySummary in
                let key = change.adding(days: offset, calendar: brussels), before = key.adding(days: -1, calendar: brussels)
                let bed = TestSupport.date(before.year, before.month, before.day, 23, timeZone: brussels.timeZone)
                let wake = TestSupport.date(key.year, key.month, key.day, 7, timeZone: brussels.timeZone)
                let minutes = Int(wake.timeIntervalSince(bed) / 60)
                return DaySummary(day: key, sleep: SleepDetail(bedtime: bed, wakeTime: wake, inBedMinutes: minutes, asleepMinutes: minutes,
                                                               latencyMinutes: 0, awakeMinutes: 0, disturbances: 0))
            }
            XCTAssertEqual(SleepConsistency.score(days, calendar: brussels), 100)
        }
    }

    func testOnlyTheLastFourNightsCount() {
        let same = (0..<4).map { slept($0, from: 0, to: 8) }
        XCTAssertEqual(SleepConsistency.score(same + [slept(4, from: 9, to: 14)], calendar: calendar), 100)
    }
}
