import XCTest
@testable import UmbraKit

final class UmbraAgeTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return calendar
    }()

    private func day(_ offset: Int, from now: Date, sleepHours: Double = 7, bedHour: Int = 23,
                     vo2: Double? = nil, zones: [Int]? = nil) -> DaySummary {
        let date = calendar.date(byAdding: .day, value: -offset, to: now)!
        let key = DayKey(date, calendar: calendar)
        let start = key.startDate(in: calendar)
        let bed = calendar.date(byAdding: .hour, value: bedHour - 24, to: start)!
        let wake = bed.addingTimeInterval(sleepHours * 3600)
        let minutes = Int(sleepHours * 60)
        return DaySummary(day: key, sleepHours: sleepHours, vo2Max: vo2,
                          sleep: SleepDetail(bedtime: bed, wakeTime: wake, inBedMinutes: minutes, asleepMinutes: minutes,
                                             latencyMinutes: 0, awakeMinutes: 0, disturbances: 0),
                          zoneMinutes: zones)
    }

    private let now = Date(timeIntervalSince1970: 1_798_000_000)

    func testGompertzTurnsHazardIntoYears() {
        XCTAssertEqual(UmbraAge.years(fromHazardRatio: 1.09), 1, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.years(fromHazardRatio: 1), 0, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.years(fromHazardRatio: 2), 8.04, accuracy: 0.01)
    }

    func testDoseResponseCurvesMatchThePapers() {
        XCTAssertEqual(UmbraAge.sleepDurationRatio(hours: 6), 1.06, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.sleepDurationRatio(hours: 8), 1.13, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.regularityRatio(sri: 60), 1.53, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.regularityRatio(sri: 81), 1.0, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.activityRatio(weeklyMinutes: 150), 0.69, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.activityRatio(weeklyMinutes: 1000), 0.61, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.stepsRatio(steps: 8000, age: 23), 0.85, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.stepsRatio(steps: 20000, age: 23), pow(0.85, 3), accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.strengthRatio(weeklyMinutes: 40), 0.83, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.referenceVO2Max(age: 25, sex: .male), 48.0, accuracy: 1e-9)
        XCTAssertEqual(UmbraAge.referenceVO2Max(age: 30, sex: .female), (37.6 + 30.9) / 2, accuracy: 1e-9)
    }

    func testNeedsThreeWeeks() {
        let days = (0..<20).map { day($0, from: now) }
        XCTAssertNil(UmbraAge.calculate(days: days, age: 23, sex: .male, now: now, calendar: calendar))
    }

    func testTheReferencePersonIsTheirOwnAge() {
        // 7 h every night at the same time, VO₂max at the norm, 150 min/wk moderate activity.
        let days = (0..<28).map { day($0, from: now, vo2: 48.0, zones: [0, 21, 0, 0, 0]) }
        let result = UmbraAge.calculate(days: days, age: 25, sex: .male, now: now, calendar: calendar)!
        // Everything at the reference except sleep regularity, which is perfect (HR 0.90).
        XCTAssertEqual(result.age, 25 + UmbraAge.years(fromHazardRatio: 0.9), accuracy: 0.15)
        // Perfectly regular sleep scores SRI 100, a bit better than the median.
        XCTAssertLessThan(result.factors.first { $0.name == "Sleep consistency" }!.years, 0)
    }

    func testFitterAndMoreActiveIsYounger() {
        let fit = (0..<28).map { day($0, from: now, vo2: 58, zones: [0, 30, 10, 10, 0]) }
        let unfit = (0..<28).map { day($0, from: now, sleepHours: 5.5, bedHour: $0.isMultiple(of: 2) ? 22 : 26, vo2: 38, zones: [0, 2, 0, 0, 0]) }
        let young = UmbraAge.calculate(days: fit, age: 25, sex: .male, now: now, calendar: calendar)!
        let old = UmbraAge.calculate(days: unfit, age: 25, sex: .male, now: now, calendar: calendar)!
        XCTAssertLessThan(young.age, 25)
        XCTAssertGreaterThan(old.age, 25)
        XCTAssertLessThanOrEqual(abs(old.difference), 10)
    }

    func testSummerTimeDoesNotMakeSleepIrregular() throws {
        let zone = calendar.timeZone
        // 23:00–07:00 on the clock, 25 March to 4 April 2026. The clock changes on the 29th.
        let nights = (0..<11).map { offset -> SleepDetail in
            let key = DayKey(year: 2026, month: 3, day: 25).adding(days: offset, calendar: calendar)
            let before = key.adding(days: -1, calendar: calendar)
            return SleepDetail(bedtime: TestSupport.date(before.year, before.month, before.day, 23, timeZone: zone),
                               wakeTime: TestSupport.date(key.year, key.month, key.day, 7, timeZone: zone),
                               inBedMinutes: 480, asleepMinutes: 480, latencyMinutes: 0, awakeMinutes: 0, disturbances: 0)
        }
        XCTAssertEqual(try XCTUnwrap(UmbraAge.sleepRegularityIndex(nights: nights, calendar: calendar)), 100, accuracy: 1e-9)
    }

    func testRegularityCountsTheMinutesThatDiffer() throws {
        // Every other night an hour later to bed and up: 120 of the 1440 minutes differ.
        let nights = (0..<9).map { offset -> SleepDetail in
            let bed = TestSupport.date(2026, 12, 1 + offset, offset % 2 == 0 ? 0 : 1, timeZone: calendar.timeZone)
            return SleepDetail(bedtime: bed, wakeTime: bed.addingTimeInterval(8 * 3600), inBedMinutes: 480, asleepMinutes: 480,
                               latencyMinutes: 0, awakeMinutes: 0, disturbances: 0)
        }
        XCTAssertEqual(try XCTUnwrap(UmbraAge.sleepRegularityIndex(nights: nights, calendar: calendar)), 200.0 * 1320 / 1440 - 100, accuracy: 1e-9)
    }

    func testIrregularSleepLowersTheRegularityIndex() {
        let regular = (0..<14).compactMap { day($0, from: now).sleep }
        let irregular = (0..<14).compactMap { day($0, from: now, bedHour: $0.isMultiple(of: 2) ? 21 : 27).sleep }
        let a = UmbraAge.sleepRegularityIndex(nights: regular, calendar: calendar)!
        let b = UmbraAge.sleepRegularityIndex(nights: irregular, calendar: calendar)!
        XCTAssertEqual(a, 100, accuracy: 1)
        XCTAssertLessThan(b, 60)
    }
}
