import XCTest
@testable import UmbraKit

// Expected numbers below were worked out separately in Python (see design/test_vectors.py).

final class StatisticsTests: XCTestCase {
    func testMeanAndSampleStandardDeviation() {
        let values: [Double] = [2, 4, 4, 4, 5, 5, 7, 9]
        XCTAssertEqual(Statistics.mean(values), 5)
        XCTAssertEqual(Statistics.standardDeviation(values)!, 2.138089935, accuracy: 1e-9)
        XCTAssertNil(Statistics.mean([]))
        XCTAssertNil(Statistics.standardDeviation([1]))
    }

    func testBaselineZScore() {
        let baseline = Baseline(mean: 60, standardDeviation: 10)
        XCTAssertEqual(baseline.zScore(75), 1.5)
        XCTAssertEqual(Baseline(mean: 60, standardDeviation: 0).zScore(99), 0)
        XCTAssertNil(Baseline(values: [1]))
        XCTAssertEqual(Baseline(values: [2, 4, 4, 4, 5, 5, 7, 9])?.mean, 5)
    }

    func testLowestRollingMean() {
        XCTAssertEqual(Statistics.lowestRollingMean([70, 68, 60, 55, 54, 56, 58, 65], window: 5)!, 56.6, accuracy: 1e-9)
        XCTAssertNil(Statistics.lowestRollingMean([1, 2], window: 3))
        XCTAssertNil(Statistics.lowestRollingMean([1, 2], window: 0))
    }

    func testClamp() {
        XCTAssertEqual(Statistics.clamp(5, 0, 3), 3)
        XCTAssertEqual(Statistics.clamp(-1, 0, 3), 0)
        XCTAssertEqual(Statistics.clamp(2, 0, 3), 2)
    }
}

final class HeartRateVariabilityTests: XCTestCase {
    func testCleaningDropsOutOfRangeAndJumpyBeats() {
        let cleaned = HeartRateVariability.clean([800, 810, 1500, 805, 250, 820, 2100])
        XCTAssertEqual(cleaned, [800, 810, 805, 820])
    }

    func testCleaningComparesWithLastGoodBeat() {
        // 1000 is a 25% jump from 800, so it goes; 830 is close to 800, so it stays.
        XCTAssertEqual(HeartRateVariability.clean([800, 1000, 830]), [800, 830])
    }

    func testRMSSD() {
        XCTAssertEqual(HeartRateVariability.rmssd([800, 810, 805, 820])!, 10.801234497, accuracy: 1e-9)
        XCTAssertEqual(HeartRateVariability.rmssd([900, 900, 900]), 0)
        XCTAssertNil(HeartRateVariability.rmssd([900]))
    }

    func testRestingHeartRateUsesLowestFiveMinutes() {
        XCTAssertEqual(RestingHeartRate.fromSleep(minuteHeartRates: [70, 68, 60, 55, 54, 56, 58, 65])!, 56.6, accuracy: 1e-9)
    }

    func testRestingHeartRateIgnoresMissingMinutes() {
        XCTAssertEqual(RestingHeartRate.fromSleep(minuteHeartRates: [0, 50, 50, 0, 50, 50, 50, 0])!, 50, accuracy: 1e-9)
        XCTAssertNil(RestingHeartRate.fromSleep(minuteHeartRates: [0, 0, 50]))
    }

    func testTanakaMaxHeartRate() {
        XCTAssertEqual(MaxHeartRate.estimated(age: 23), 191.9, accuracy: 1e-9)
        XCTAssertEqual(MaxHeartRate.estimated(age: 40), 180, accuracy: 1e-9)
    }
}

final class ZoneAndStrainTests: XCTestCase {
    func testZoneBoundaries() {
        let max = 200.0
        XCTAssertEqual(HeartRateZones.zone(heartRate: 99, maxHeartRate: max), 0)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 100, maxHeartRate: max), 1)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 120, maxHeartRate: max), 2)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 140, maxHeartRate: max), 3)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 160, maxHeartRate: max), 4)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 180, maxHeartRate: max), 5)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 230, maxHeartRate: max), 5)
        XCTAssertEqual(HeartRateZones.zone(heartRate: 150, maxHeartRate: 0), 0)
    }

    func testMinutesPerZone() {
        let minutes = HeartRateZones.minutesPerZone(heartRates: [90, 110, 110, 185, 0], sampleMinutes: 0.5, maxHeartRate: 200)
        XCTAssertEqual(minutes, [0.5, 1.0, 0, 0, 0, 0.5])
    }

    func testTRIMPForMenAndWomen() {
        XCTAssertEqual(Strain.trimp(heartRate: 150, restingHeartRate: 60, maxHeartRate: 190, minutes: 1, sex: .male), 1.674004879, accuracy: 1e-8)
        XCTAssertEqual(Strain.trimp(heartRate: 150, restingHeartRate: 60, maxHeartRate: 190, minutes: 1, sex: .female), 1.891946468, accuracy: 1e-8)
    }

    func testTRIMPEdgeCases() {
        XCTAssertEqual(Strain.trimp(heartRate: 50, restingHeartRate: 60, maxHeartRate: 190, minutes: 1, sex: .male), 0)
        XCTAssertEqual(Strain.trimp(heartRate: 150, restingHeartRate: 60, maxHeartRate: 60, minutes: 1, sex: .male), 0)
        XCTAssertEqual(Strain.trimp(heartRate: 150, restingHeartRate: 60, maxHeartRate: 190, minutes: 0, sex: .male), 0)
    }

    func testLoadSkipsMissingSamples() {
        let load = Strain.load(heartRates: [100, 120, 140, 160, 0], sampleMinutes: 1, restingHeartRate: 60, maxHeartRate: 190, sex: .male)
        XCTAssertEqual(load, 4.511791869, accuracy: 1e-8)
    }

    func testStrainScoreCurve() {
        XCTAssertEqual(Strain.score(load: 0), 0)
        XCTAssertEqual(Strain.score(load: 100), 13.274531735, accuracy: 1e-8)
        XCTAssertEqual(Strain.score(load: 50), 8.262856146, accuracy: 1e-8)
        XCTAssertLessThan(Strain.score(load: 10_000), 21.000001)
        XCTAssertLessThan(Strain.score(load: 100), Strain.score(load: 101))
    }
}

final class RecoveryTests: XCTestCase {
    let baselines = Recovery.Baselines(
        hrv: Baseline(mean: 70, standardDeviation: 10),
        restingHeartRate: Baseline(mean: 55, standardDeviation: 3),
        sleepPerformance: Baseline(mean: 85, standardDeviation: 8),
        respiratoryRate: Baseline(mean: 15, standardDeviation: 0.5)
    )

    func testANormalDayIsFiftyPercent() {
        let today = Recovery.Inputs(hrv: 70, restingHeartRate: 55, sleepPerformance: 85, respiratoryRate: 15)
        XCTAssertEqual(Recovery.score(today, baselines: baselines), 50, accuracy: 1e-9)
    }

    func testHigherHRVRaisesRecovery() {
        let today = Recovery.Inputs(hrv: 80, restingHeartRate: 55, sleepPerformance: 85, respiratoryRate: 15)
        XCTAssertEqual(Recovery.score(today, baselines: baselines), 67.260701707, accuracy: 1e-8)
    }

    func testABadNightLowersRecovery() {
        let today = Recovery.Inputs(hrv: 60, restingHeartRate: 58, sleepPerformance: 77, respiratoryRate: 15.5)
        XCTAssertEqual(Recovery.score(today, baselines: baselines), 23.147521650, accuracy: 1e-8)
    }

    func testRecoveryStaysBetweenZeroAndHundred() {
        let extreme = Recovery.Inputs(hrv: 500, restingHeartRate: 20, sleepPerformance: 100, respiratoryRate: 5)
        let score = Recovery.score(extreme, baselines: baselines)
        XCTAssertLessThanOrEqual(score, 100)
        XCTAssertGreaterThan(score, 99)
    }

    func testZones() {
        XCTAssertEqual(RecoveryZone(score: 0), .red)
        XCTAssertEqual(RecoveryZone(score: 33.4), .red)
        XCTAssertEqual(RecoveryZone(score: 33.5), .yellow)
        XCTAssertEqual(RecoveryZone(score: 66), .yellow)
        XCTAssertEqual(RecoveryZone(score: 67), .green)
        XCTAssertEqual(Recovery.zone(for: 100), .green)
    }
}

final class StressCaloriesVO2Tests: XCTestCase {
    let heartRate = Baseline(mean: 70, standardDeviation: 5)
    let hrv = Baseline(mean: 60, standardDeviation: 10)

    func testStressAtBaselineIsOne() {
        XCTAssertEqual(StressMonitor.score(heartRate: 70, hrv: 60, heartRateBaseline: heartRate, hrvBaseline: hrv, isMoving: false), 1)
    }

    func testStressIsCappedAtZeroAndThree() {
        XCTAssertEqual(StressMonitor.score(heartRate: 80, hrv: 40, heartRateBaseline: heartRate, hrvBaseline: hrv, isMoving: false), 3)
        XCTAssertEqual(StressMonitor.score(heartRate: 55, hrv: 90, heartRateBaseline: heartRate, hrvBaseline: hrv, isMoving: false), 0)
        XCTAssertEqual(StressMonitor.score(heartRate: 95, hrv: 20, heartRateBaseline: heartRate, hrvBaseline: hrv, isMoving: false), 3)
    }

    func testMovementIsNotStress() {
        XCTAssertNil(StressMonitor.score(heartRate: 150, hrv: 20, heartRateBaseline: heartRate, hrvBaseline: hrv, isMoving: true))
    }

    func testStressLevels() {
        XCTAssertEqual(StressMonitor.level(for: 0.4), .low)
        XCTAssertEqual(StressMonitor.level(for: 1.5), .medium)
        XCTAssertEqual(StressMonitor.level(for: 2.0), .high)
    }

    func testMifflinStJeor() {
        XCTAssertEqual(Calories.restingPerDay(weightKg: 75, heightCm: 180, age: 23, sex: .male), 1765, accuracy: 1e-9)
        XCTAssertEqual(Calories.restingPerDay(weightKg: 60, heightCm: 165, age: 23, sex: .female), 1355.25, accuracy: 1e-9)
    }

    func testKeytel() {
        XCTAssertEqual(Calories.activePerMinute(heartRate: 140, weightKg: 75, age: 23, sex: .male), 12.614292543, accuracy: 1e-8)
        XCTAssertEqual(Calories.activePerMinute(heartRate: 140, weightKg: 60, age: 23, sex: .female), 8.683030593, accuracy: 1e-8)
        XCTAssertEqual(Calories.activePerMinute(heartRate: 20, weightKg: 75, age: 23, sex: .male), 0)
    }

    func testDailyTotalMixesRestingAndActiveMinutes() {
        let total = Calories.total(minuteHeartRates: [60, 80, 140], weightKg: 75, heightCm: 180, age: 23, sex: .male)
        XCTAssertEqual(total, 15.065681432, accuracy: 1e-8)
    }

    func testUthVO2Max() {
        XCTAssertEqual(VO2Max.uth(maxHeartRate: 192, restingHeartRate: 55)!, 53.410909091, accuracy: 1e-8)
        XCTAssertNil(VO2Max.uth(maxHeartRate: 192, restingHeartRate: 0))
        XCTAssertNil(VO2Max.uth(maxHeartRate: 50, restingHeartRate: 55))
    }
}

final class SleepPlannerTests: XCTestCase {
    func testGoalFractions() {
        XCTAssertEqual(SleepGoal.peak.fraction, 1.0)
        XCTAssertEqual(SleepGoal.perform.fraction, 0.85)
        XCTAssertEqual(SleepGoal.getBy.fraction, 0.70)
        XCTAssertEqual(SleepGoal.allCases.map(\.title), ["Peak", "Perform", "Get by"])
    }

    func testSleepNeedBaseline() {
        XCTAssertEqual(SleepPlanner.sleepNeed(.init()), 8)
    }

    func testSleepNeedAddsStrainAndDebtAndSubtractsNaps() {
        let need = SleepPlanner.sleepNeed(.init(baselineHours: 8, dayStrain: 15, typicalStrain: 10, sleepDebtHours: 1, napHours: 0.5))
        // 8 + 25 min + 30 min − 30 min
        XCTAssertEqual(need, 8 + 25.0 / 60, accuracy: 1e-9)
    }

    func testEasyDayAddsNothingAndNeedNeverGoesNegative() {
        XCTAssertEqual(SleepPlanner.sleepNeed(.init(dayStrain: 4, typicalStrain: 10)), 8)
        XCTAssertEqual(SleepPlanner.sleepNeed(.init(baselineHours: 1, napHours: 5)), 0)
    }

    func testTimeInBed() {
        XCTAssertEqual(SleepPlanner.timeInBed(needHours: 8, goal: .perform, efficiency: 0.9), 7.555555556, accuracy: 1e-8)
        XCTAssertEqual(SleepPlanner.timeInBed(needHours: 8, goal: .peak, efficiency: 0), 8)
    }

    func testRecommendedBedtimeMatchesThePlanExample() {
        let alarm = TestSupport.date(2026, 12, 13, 7, 0)
        let bedtime = SleepPlanner.recommendedBedtime(wakeAt: alarm, needHours: 8, goal: .perform)
        XCTAssertEqual(bedtime.timeIntervalSince1970, TestSupport.date(2026, 12, 12, 23, 11, 40).timeIntervalSince1970, accuracy: 0.001)
    }

    func testSleepPerformance() {
        XCTAssertEqual(SleepPlanner.performance(sleptHours: 6, needHours: 8), 75)
        XCTAssertEqual(SleepPlanner.performance(sleptHours: 10, needHours: 8), 100)
        XCTAssertEqual(SleepPlanner.performance(sleptHours: 6, needHours: 0), 0)
    }
}

final class SolarCalculatorTests: XCTestCase {
    let amsterdam = (latitude: 52.3676, longitude: 4.9041)
    let cet = TimeZone(identifier: "Europe/Amsterdam")!

    func testAmsterdamWinterSolstice() throws {
        let day = TestSupport.date(2026, 12, 21, 12, 0, timeZone: cet)
        let sunset = try XCTUnwrap(SolarCalculator.sunset(on: day, latitude: amsterdam.latitude, longitude: amsterdam.longitude, timeZone: cet))
        let sunrise = try XCTUnwrap(SolarCalculator.sunrise(on: day, latitude: amsterdam.latitude, longitude: amsterdam.longitude, timeZone: cet))
        // Published times: sunset 16:29, sunrise 08:48 local (CET).
        XCTAssertEqual(sunset.timeIntervalSince1970, TestSupport.date(2026, 12, 21, 16, 29, timeZone: cet).timeIntervalSince1970, accuracy: 120)
        XCTAssertEqual(sunrise.timeIntervalSince1970, TestSupport.date(2026, 12, 21, 8, 48, timeZone: cet).timeIntervalSince1970, accuracy: 120)
    }

    func testAmsterdamSummerSolstice() throws {
        let day = TestSupport.date(2026, 6, 21, 12, 0, timeZone: cet)
        let sunset = try XCTUnwrap(SolarCalculator.sunset(on: day, latitude: amsterdam.latitude, longitude: amsterdam.longitude, timeZone: cet))
        XCTAssertEqual(sunset.timeIntervalSince1970, TestSupport.date(2026, 6, 21, 22, 6, timeZone: cet).timeIntervalSince1970, accuracy: 120)
    }

    func testWesternLongitude() throws {
        let newYork = TimeZone(identifier: "America/New_York")!
        let day = TestSupport.date(2026, 12, 12, 12, 0, timeZone: newYork)
        let sunset = try XCTUnwrap(SolarCalculator.sunset(on: day, latitude: 40.7128, longitude: -74.0060, timeZone: newYork))
        XCTAssertEqual(sunset.timeIntervalSince1970, TestSupport.date(2026, 12, 12, 16, 28, timeZone: newYork).timeIntervalSince1970, accuracy: 120)
    }

    func testPolarNightHasNoSunset() {
        let oslo = TimeZone(identifier: "Europe/Oslo")!
        let day = TestSupport.date(2026, 12, 21, 12, 0, timeZone: oslo)
        XCTAssertNil(SolarCalculator.sunset(on: day, latitude: 69.6492, longitude: 18.9553, timeZone: oslo))
    }
}
