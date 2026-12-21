import XCTest
@testable import UmbraKit

final class DashboardMetricTests: XCTestCase {
    let calendar = TestSupport.calendar
    let today = DayKey(year: 2026, month: 12, day: 18)

    private func day(_ back: Int, steps: Int? = nil, hrv: Double? = nil, rhr: Double? = nil, zones: [Int]? = nil) -> DaySummary {
        DaySummary(day: today.adding(days: -back, calendar: calendar), hrv: hrv, restingHeartRate: rhr, steps: steps, zoneMinutes: zones)
    }

    func testHigherHRVIsGoodAndShowsAverage() {
        let row = DashboardRow.make(.hrv, today: day(0, hrv: 129), history: [day(1, hrv: 110), day(2, hrv: 118)], locale: TestSupport.english)
        XCTAssertEqual(row.value, "129")
        XCTAssertEqual(row.average, "114")
        XCTAssertEqual(row.change, "+15")
        XCTAssertEqual(row.trend, .up)
        XCTAssertEqual(row.isGood, true)
    }

    func testLowerRestingHeartRateIsGood() {
        let row = DashboardRow.make(.restingHeartRate, today: day(0, rhr: 44), history: [day(1, rhr: 54)], locale: TestSupport.english)
        XCTAssertEqual(row.trend, .down)
        XCTAssertEqual(row.change, "−10")
        XCTAssertEqual(row.isGood, true)
    }

    func testStepsGroupedAndFewerIsBad() {
        let row = DashboardRow.make(.steps, today: day(0, steps: 0), history: [day(1, steps: 7531)], locale: Locale(identifier: "en_US"))
        XCTAssertEqual(row.value, "0")
        XCTAssertEqual(row.average, "7,531")
        XCTAssertEqual(row.isGood, false)
    }

    func testSmallChangeIsFlat() {
        let row = DashboardRow.make(.hrv, today: day(0, hrv: 100), history: [day(1, hrv: 101)], locale: TestSupport.english)
        XCTAssertEqual(row.trend, .flat)
        XCTAssertNil(row.isGood)
    }

    func testNoHistoryMeansNoArrow() {
        let row = DashboardRow.make(.hrv, today: day(0, hrv: 80), history: [], locale: TestSupport.english)
        XCTAssertEqual(row.average, "—")
        XCTAssertNil(row.trend)
        XCTAssertNil(row.change)
    }

    func testWeeklyZonesAddUpTheWeekAndCompareWithEarlierWeeks() {
        // This week: 7 days × 30 min in zones 1–3 = 3:30. Last week: 7 × 10 = 1:10.
        let history = (1..<14).map { day($0, zones: [$0 < 7 ? 30 : 10, 0, 0, 0, 0]) }
        let row = DashboardRow.make(.hrZones13, today: day(0, zones: [10, 10, 10, 2, 0]), history: history, locale: TestSupport.english)
        XCTAssertEqual(row.value, "3:30")
        XCTAssertEqual(row.average, "1:10")
        XCTAssertEqual(row.trend, .up)
        XCTAssertEqual(DashboardMetric.hrZones45.value(in: day(0, zones: [10, 10, 10, 2, 3])), 5)
    }

    func testDurationsFormatAsHoursMinutes() {
        XCTAssertEqual(DashboardMetric.strengthTime.format(104, locale: TestSupport.english), "1:44")
    }

    func testSeriesIsOldestFirstWithAverageOfFilledDays() {
        let byDay = Dictionary(uniqueKeysWithValues: [day(0, steps: 5000), day(2, steps: 14000)].map { ($0.day, $0) })
        let series = MetricSeries.make(.steps, endingOn: today, count: 7, calendar: calendar) { byDay[$0] }
        XCTAssertEqual(series.bars.count, 7)
        XCTAssertEqual(series.bars.last?.day, today)
        XCTAssertEqual(series.bars.first?.day, today.adding(days: -6, calendar: calendar))
        XCTAssertEqual(series.average, 9500)
        XCTAssertEqual(series.highest?.value, 14000)
        XCTAssertEqual(series.lowest?.value, 5000)
    }

    func testCleanDropsUnknownAndRepeatedNames() {
        XCTAssertEqual(DashboardMetric.clean(["steps", "future", "hrv", "steps"]), [.steps, .hrv])
    }

    func testSettingsKeepDashboardListAndDefaultWhenMissing() throws {
        var settings = AppSettings()
        settings.dashboardMetrics = [.steps, .timeInBed]
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertEqual(decoded.dashboardMetrics, [.steps, .timeInBed])
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{\"alarmHour\": 6}".utf8))
        XCTAssertEqual(old.dashboardMetrics, DashboardMetric.defaults)
    }

    func testStressBandsClipSleepToTheDayAndMarkNaps() {
        let start = today.startDate(in: calendar)
        let sleep = ActivitySummary(id: "s", kind: .sleep, start: start.addingTimeInterval(-60 * 60), end: start.addingTimeInterval(9.5 * 3600),
                                    strain: 0, averageHeartRate: 50, maxHeartRate: 60, calories: 0, wasAutoDetected: true)
        let nap = ActivitySummary(id: "n", kind: .nap, start: start.addingTimeInterval(14 * 3600), end: start.addingTimeInterval(14.5 * 3600),
                                  strain: 0, averageHeartRate: 50, maxHeartRate: 60, calories: 0, wasAutoDetected: true)
        let summary = DaySummary(day: today, activities: [nap, sleep])
        let bands = StressBands.make(day: today, summary: summary, calendar: calendar)
        XCTAssertEqual(bands, [
            StressBands.Band(startMinute: 0, endMinute: 570, isNap: false),
            StressBands.Band(startMinute: 840, endMinute: 870, isNap: true)
        ])
    }
}
