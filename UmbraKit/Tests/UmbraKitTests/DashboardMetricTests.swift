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

    func testClockTimesAroundMidnight() throws {
        func night(_ back: Int, bed: (Int, Int), wake: (Int, Int)) -> DaySummary {
            let bedDay = bed.0 < 12 ? 18 : 17
            return DaySummary(day: today.adding(days: -back, calendar: calendar),
                              sleep: SleepDetail(bedtime: TestSupport.date(2026, 12, bedDay, bed.0, bed.1), wakeTime: TestSupport.date(2026, 12, 18, wake.0, wake.1),
                                                 inBedMinutes: 480, asleepMinutes: 450, latencyMinutes: 5, awakeMinutes: 25, disturbances: 2))
        }
        let zone = calendar.timeZone, dutch = Locale(identifier: "nl_BE")
        let early = try XCTUnwrap(DashboardMetric.bedtime.value(in: night(0, bed: (23, 30), wake: (7, 0)), timeZone: zone))
        let late = try XCTUnwrap(DashboardMetric.bedtime.value(in: night(1, bed: (0, 30), wake: (12, 15)), timeZone: zone))
        XCTAssertEqual(late - early, 60)
        XCTAssertEqual(DashboardMetric.bedtime.format((early + late) / 2, locale: dutch), "00:00")
        XCTAssertEqual(DashboardMetric.bedtime.formatDifference(25, locale: dutch), "0:25")
        let noon = try XCTUnwrap(DashboardMetric.wakeTime.value(in: night(1, bed: (0, 30), wake: (12, 15)), timeZone: zone))
        XCTAssertEqual(DashboardMetric.wakeTime.format(noon, locale: dutch), "12:15")
        XCTAssertNil(DashboardMetric.bedtime.value(in: day(0)))
    }

    func testNewLines() {
        var summary = day(0)
        XCTAssertNil(DashboardMetric.calmTime.value(in: summary))
        XCTAssertNil(DashboardMetric.heartDip.value(in: summary))
        summary.stress = [StressPoint(minuteOfDay: 600, value: 0.4), StressPoint(minuteOfDay: 615, value: 1.8), StressPoint(minuteOfDay: 630, value: 0.8)]
        summary.stressBaseline = Baseline(mean: 80, standardDeviation: 5)
        summary.sleepStressBaseline = Baseline(mean: 60, standardDeviation: 3)
        summary.sleepHours = 7
        summary.sleepNeedHours = 8.5
        summary.calories = 2600
        summary.restingCalories = 1900
        XCTAssertEqual(DashboardMetric.calmTime.value(in: summary), 30)
        XCTAssertEqual(DashboardMetric.averageStress.value(in: summary)!, 1, accuracy: 0.001)
        XCTAssertEqual(DashboardMetric.heartDip.value(in: summary), 25)
        XCTAssertEqual(DashboardMetric.sleepDebt.value(in: summary), 90)
        XCTAssertEqual(DashboardMetric.activeCalories.value(in: summary), 700)
    }

    func testEveryLineCanBeAddedOnce() {
        let all = DashboardMetric.Group.allCases.flatMap { DashboardMetric.choices($0, without: [.hrv], hasBloodOxygen: true) }
        XCTAssertEqual(all.count, DashboardMetric.allCases.count - 1, "All but the one you have")
        XCTAssertFalse(DashboardMetric.choices(.heart, without: [], hasBloodOxygen: false).contains(.bloodOxygen), "The band never measured it")
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertEqual(DashboardMetric.defaults.count, 8, "New lines don't add themselves")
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
