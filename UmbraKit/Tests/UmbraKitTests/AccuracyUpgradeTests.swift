import XCTest
@testable import UmbraKit

/// The research-based upgrades: ln HRV with a 7-night average, sleep stages from heart rate,
/// calibrated calories and learned max heart rate.
final class AccuracyUpgradeTests: XCTestCase {
    // MARK: HRV

    func testBlendIsMostlyLastNight() throws {
        let blended = try XCTUnwrap(HRVReadiness.blended(lastNight: 60, earlier: [40, 40, 40, 40, 40, 40]))
        // 0.7 × ln 60 + 0.3 × mean(ln 60, six × ln 40)
        let expected = 0.7 * log(60.0) + 0.3 * ((log(60.0) + 6 * log(40.0)) / 7)
        XCTAssertEqual(blended, expected, accuracy: 1e-12)
        XCTAssertNil(HRVReadiness.blended(lastNight: 0, earlier: []))
    }

    func testBaselineUsesLogAndOnly30Nights() throws {
        let nights = Array(repeating: 50.0, count: 30) + Array(repeating: 500.0, count: 10)
        let base = try XCTUnwrap(HRVReadiness.baseline(earlier: nights))
        XCTAssertEqual(base.mean, log(50), accuracy: 1e-12)
    }

    func testTrendAgainstSmallestWorthwhileChange() {
        let normal = (0..<30).map { 50.0 + Double($0 % 5) - 2 }   // 48…52
        XCTAssertEqual(HRVReadiness.trend(nights: Array(repeating: 50, count: 7) + normal), .normal)
        XCTAssertEqual(HRVReadiness.trend(nights: Array(repeating: 58, count: 7) + normal), .above)
        XCTAssertEqual(HRVReadiness.trend(nights: Array(repeating: 42, count: 7) + normal), .below)
        XCTAssertNil(HRVReadiness.trend(nights: Array(repeating: 50, count: 10)), "Needs two weeks")
    }

    // MARK: Sleep stages

    /// 7 hours: two slow steady stretches early (deep-like), two fast jumpy ones late (REM-like).
    var night: [Double] {
        (0..<420).map { minute in
            if (20..<60).contains(minute) || (100..<140).contains(minute) { return 48 }
            if (320..<350).contains(minute) || (380..<410).contains(minute) { return 62 + (minute % 2 == 0 ? -6 : 6) }
            return 56 + (minute % 2 == 0 ? -1 : 1)
        }
    }

    func testDeepEarlyAndREMLate() throws {
        let stages = try XCTUnwrap(SleepStages.classify(heartRates: night, asleep: Array(repeating: true, count: 420)))
        let deep = stages.indices.filter { stages[$0] == .deep }
        let rem = stages.indices.filter { stages[$0] == .rem }
        XCTAssertFalse(deep.isEmpty)
        XCTAssertFalse(rem.isEmpty)
        XCTAssertTrue(deep.allSatisfy { $0 < 200 }, "Deep sleep is in the first half")
        XCTAssertTrue(rem.allSatisfy { $0 >= SleepStages.noREMMinutes }, "No REM in the first hour")
        XCTAssertGreaterThan(Double(rem.filter { $0 >= 250 }.count) / Double(rem.count), 0.85, "REM is mostly late")
    }

    /// The same person, one normal night and one with a single short REM stretch: the second has to show less REM.
    func testANightWithLessREMShowsLessREM() throws {
        let asleep = Array(repeating: true, count: 420)
        var little = night
        for minute in 320..<410 where !(320..<332).contains(minute) { little[minute] = 56 + (minute % 2 == 0 ? -1 : 1) }
        let normal = try XCTUnwrap(SleepStages.levels(heartRates: night, asleep: asleep))
        func rem(_ heartRates: [Double]) throws -> Int {
            try XCTUnwrap(SleepStages.classify(heartRates: heartRates, asleep: asleep, earlier: [normal, normal, normal])).filter { $0 == .rem }.count
        }
        XCTAssertGreaterThan(try rem(night), 40)
        XCTAssertLessThan(try rem(little), try rem(night) / 2)
    }

    func testAFlatNightIsAllLight() throws {
        let stages = try XCTUnwrap(SleepStages.classify(heartRates: Array(repeating: 50, count: 300), asleep: Array(repeating: true, count: 300)))
        XCTAssertTrue(stages.allSatisfy { $0 == .light })
    }

    func testShortNightsGetNoStages() {
        XCTAssertNil(SleepStages.classify(heartRates: Array(repeating: 55, count: 90), asleep: Array(repeating: true, count: 90)))
    }

    func testAnalyzeAddsStagesThatSumToSleep() throws {
        let start = TestSupport.date(2026, 12, 18, 23)
        let minutes = night.enumerated().map { MinuteHeartRate(time: start.addingTimeInterval(Double($0.offset) * 60), bpm: $0.element) }
        let detail = SleepAnalysis.analyze(minutes: minutes, start: start, end: start.addingTimeInterval(420 * 60))
        let light = try XCTUnwrap(detail.lightMinutes), deep = try XCTUnwrap(detail.deepMinutes), rem = try XCTUnwrap(detail.remMinutes)
        XCTAssertEqual(light + deep + rem, detail.asleepMinutes)
        XCTAssertGreaterThan(deep, 0)
    }

    // MARK: Calories

    func testCalibratedBurnFollowsHeartRateReserve() throws {
        // 75 kg, resting 55, max 195, VO₂ max 50: at 150 bpm that's 68% of reserve →
        // VO₂ = 3.5 + 0.679 × 46.5 ≈ 35.1 ml/kg/min → 2.63 L/min → ≈ 13.2 kcal/min.
        let burn = try XCTUnwrap(Energy.calibratedPerMinute(heartRate: 150, restingHeartRate: 55, maxHeartRate: 195, vo2Max: 50, weightKg: 75))
        let share = 95.0 / 140.0
        XCTAssertEqual(burn, (3.5 + share * 46.5) * 75 / 1000 * 5, accuracy: 1e-9)
        XCTAssertEqual(burn, 13.2, accuracy: 0.1)
    }

    func testBelowFlexPointIsResting() {
        // 30% of reserve = 97 bpm.
        XCTAssertNil(Energy.calibratedPerMinute(heartRate: 90, restingHeartRate: 55, maxHeartRate: 195, vo2Max: 50, weightKg: 75))
        XCTAssertNotNil(Energy.calibratedPerMinute(heartRate: 100, restingHeartRate: 55, maxHeartRate: 195, vo2Max: 50, weightKg: 75))
    }

    func testBurnGrowsWithHeartRateAndFitness() throws {
        func burn(_ hr: Double, vo2: Double) throws -> Double {
            try XCTUnwrap(Energy.calibratedPerMinute(heartRate: hr, restingHeartRate: 55, maxHeartRate: 195, vo2Max: vo2, weightKg: 75))
        }
        XCTAssertLessThan(try burn(130, vo2: 50), try burn(170, vo2: 50))
        // Same share of your heart-rate reserve: a bigger engine (higher VO₂ max) burns more.
        XCTAssertLessThan(try burn(150, vo2: 40), try burn(150, vo2: 55))
    }

    // MARK: Max heart rate

    func testLearnedMaxUsesSecondHighestPeak() {
        XCTAssertEqual(MaxHeartRate.learned(dailyPeaks: [180, 201, 199, 240, 170], floor: 192), 199, "240 is a glitch, 201 could be too")
        XCTAssertNil(MaxHeartRate.learned(dailyPeaks: [201, 185], floor: 192), "Needs two days above the formula")
    }
}
