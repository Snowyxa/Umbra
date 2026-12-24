import XCTest
@testable import UmbraKit

final class CalibrationTests: XCTestCase {
    let calendar = TestSupport.calendar
    let today = DayKey(year: 2026, month: 12, day: 16)

    func testCountsDownInWords() {
        let four = Calibration(nightsRecorded: 4, nightsNeeded: 7)
        XCTAssertEqual(four.text, "4 of 7 nights")
        XCTAssertEqual(four.leftText, "3 more nights")
        XCTAssertFalse(four.isDone)
        XCTAssertEqual(Calibration(nightsRecorded: 6, nightsNeeded: 7).leftText, "1 more night")
        XCTAssertEqual(Calibration(nightsRecorded: 30, nightsNeeded: 7).text, "7 of 7 nights")
        XCTAssertTrue(Calibration(nightsRecorded: 7, nightsNeeded: 7).isDone)
    }

    func testVO2MaxWaitsForFourteenNights() {
        func day(_ nights: Int?) -> DaySummary { DaySummary(day: today, vo2Max: 60, nights: nights) }
        XCTAssertNil(day(13).shownVO2Max)
        XCTAssertEqual(day(14).shownVO2Max, 60)
        XCTAssertEqual(day(nil).shownVO2Max, 60)
        let row = DashboardRow.make(.vo2Max, today: day(4), history: [], locale: TestSupport.english)
        XCTAssertEqual(row.value, Format.missing)
        XCTAssertEqual(row.average, "4 of 14 nights")
        let plan = CardioPlan.make(recentValues: [60], age: 24, sex: .male, maxHeartRate: 190, weekZones: [], todayZones: nil,
                                   yesterdayZones: nil, recovery: nil, sportTomorrow: nil,
                                   calibration: day(4).calibration(Calibration.vo2MaxNights))
        XCTAssertNil(plan.value)
    }

    func testStressIsHiddenUntilFourNights() {
        func stress(_ nights: Int) -> HealthState.Stress {
            let day = DaySummary(day: today, stress: [StressPoint(minuteOfDay: 600, value: 1.6)], nights: nights)
            return HealthState.make(liveHeartRate: nil, today: day, history: [], minuteNow: 700, uses24Hour: true).stress
        }
        XCTAssertEqual(stress(3).time, "3 of 4 nights")
        XCTAssertNil(stress(3).score)
        XCTAssertEqual(stress(4).value, "1.6")
    }

    func testAStressfulDayScoresHigherThanYourNormal() throws {
        func windows(_ bpm: Double) -> [(start: Date, bpm: Double)] {
            let start = TestSupport.date(2026, 12, 16, 9)
            return (0..<20).map { index -> (start: Date, bpm: Double) in
                let wobble: Double = index % 2 == 0 ? 4 : -4
                return (start: start.addingTimeInterval(Double(index) * 900), bpm: bpm + wobble)
            }
        }
        func average(_ points: [StressPoint]) -> Double { points.map(\.value).reduce(0, +) / Double(points.count) }
        let normal = try XCTUnwrap(Baseline(values: windows(60).map { $0.bpm }))
        // Against itself every day averages 1.0.
        XCTAssertEqual(average(DayBuilder.stress(windows(75), earlier: [normal, normal], calendar: calendar)), 1, accuracy: 0.05)
        XCTAssertGreaterThan(average(DayBuilder.stress(windows(75), earlier: [normal, normal, normal], calendar: calendar)), 2)
        XCTAssertEqual(average(DayBuilder.stress(windows(60), earlier: [normal, normal, normal], calendar: calendar)), 1, accuracy: 0.05)
    }

    func testDaysWithDifferentAveragesWidenTheNormal() throws {
        let pooled = try XCTUnwrap(DayBuilder.pooled([Baseline(mean: 58, standardDeviation: 3), Baseline(mean: 62, standardDeviation: 3)]))
        XCTAssertEqual(pooled.mean, 60, accuracy: 1e-9)
        XCTAssertEqual(pooled.standardDeviation, 13.0.squareRoot(), accuracy: 1e-9)
        XCTAssertNil(DayBuilder.pooled([]))
    }
}
