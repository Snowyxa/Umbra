import XCTest
@testable import UmbraKit

final class LearningTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func key(_ offset: Int) -> DayKey {
        DayKey(year: 2026, month: 6, day: 1).adding(days: offset, calendar: calendar)
    }

    /// Every other night is long and rested (HRV up, resting heart rate down), the rest short and tired.
    private func nights(_ count: Int, rested: Double, tired: Double) -> [DaySummary] {
        (0..<count).map { offset in
            let good = offset % 2 == 0
            return DaySummary(day: key(offset), sleepHours: good ? rested : tired, hrv: good ? 70 : 50,
                              restingHeartRate: good ? 50 : 56)
        }
    }

    func testSleepNeedStartsStandardAndMovesToYourRestedNights() {
        XCTAssertEqual(PersonalSleep.need(nights(13, rested: 9, tired: 6), standard: 8), 8)
        XCTAssertEqual(PersonalSleep.need(nights(30, rested: 9, tired: 6), standard: 8), 9)
        XCTAssertEqual(PersonalSleep.need(nights(16, rested: 9, tired: 6), standard: 8), 8.5)
    }

    func testSleepingShortNeverTeachesANeedUnderSevenHours() {
        XCTAssertEqual(PersonalSleep.need(nights(30, rested: 5.5, tired: 5), standard: 8), 7)
    }

    func testStrainTargetMovesWithTheDaysYouBounceBackFrom() {
        let strong = (0..<22).map { DaySummary(day: key($0), recovery: 70, dayStrain: 16) }
        XCTAssertEqual(StrainCapacity.shift(strong), 3)
        XCTAssertEqual(StrainCapacity.shift(Array(strong.prefix(8))), 0)
        // Bad mornings after: nothing to learn a capacity from.
        XCTAssertEqual(StrainCapacity.shift((0..<22).map { DaySummary(day: key($0), recovery: 30, dayStrain: 16) }), 0)
        XCTAssertEqual(Insights.strainTarget(recovery: 80, shift: 2), 16...20)
        XCTAssertEqual(Insights.strainTarget(recovery: 20, shift: 2), 5...10, "A red day stays easy")
        XCTAssertEqual(Insights.strainTarget(recovery: 20, shift: -2), 3...8)
    }

    /// HRV goes up and down with the feeling, sleep the other way round.
    private func checkIns(_ count: Int) -> (history: [DaySummary], journal: Journal) {
        var journal = Journal()
        let history = (0..<count).map { offset -> DaySummary in
            let good: Double = offset % 2 == 0 ? 1 : -1
            journal[key(offset)].feeling = good > 0 ? .great : .tired
            return DaySummary(day: key(offset), recoverySignals: .init(hrv: good, restingHeartRate: 0, sleep: -good))
        }
        return (history, journal)
    }

    func testRecoveryMixLearnsFromHowYouFeel() {
        let few = checkIns(13)
        XCTAssertEqual(RecoveryMix.weights(few.history, journal: few.journal), Recovery.Weights())

        let many = checkIns(30)
        let weights = RecoveryMix.weights(many.history, journal: many.journal)
        XCTAssertGreaterThan(weights.hrv, Recovery.Weights().hrv)
        XCTAssertLessThan(weights.sleep, Recovery.Weights().sleep)
        XCTAssertEqual(weights.hrv + weights.restingHeartRate + weights.sleep + weights.respiratoryRate + weights.temperature,
                       1.05, accuracy: 1e-9)
        XCTAssertEqual(RecoveryMix.strongest(many.history, journal: many.journal), "HRV")
    }

    func testAWarmNightAndFasterBreathingPullRecoveryDown() throws {
        let earlier = (0..<10).map {
            DaySummary(day: key($0), hrv: 60, restingHeartRate: 52, respiratoryRate: 14, skinTemperature: 33)
        }
        func score(breathing: Double, temperature: Double) throws -> Double {
            let signals = try XCTUnwrap(DayBuilder.recoverySignals(hrv: 60, restingHR: 52, sleepPerformance: nil,
                                                                   breathing: breathing, temperature: temperature, earlier: earlier))
            return Recovery.score(signals)
        }
        let usual = try score(breathing: 14, temperature: 33)
        XCTAssertLessThan(try score(breathing: 17, temperature: 33), usual)
        XCTAssertLessThan(try score(breathing: 14, temperature: 34), usual)
        XCTAssertEqual(try score(breathing: 14, temperature: 32), usual, accuracy: 1e-9)
    }

    func testHabitsNeedFiveMorningsWithAndWithout() {
        var journal = Journal()
        let history = (0..<12).map { offset -> DaySummary in
            let drank = offset < 5
            journal[key(offset)].habits = drank ? [.alcohol] : []
            return DaySummary(day: key(offset), recovery: drank ? 40 : 65)
        }
        XCTAssertEqual(journal.effects(history), [.init(habit: .alcohol, difference: -25)])
        XCTAssertEqual(journal.effects(Array(history.dropFirst())), [])
    }

    func testAnUnansweredMorningDoesNotCountAsWithout() {
        var journal = Journal()
        let history = (0..<12).map { offset -> DaySummary in
            if offset < 5 { journal[key(offset)].habits = [.alcohol] }
            return DaySummary(day: key(offset), recovery: offset < 5 ? 40 : 65)
        }
        XCTAssertEqual(journal.effects(history), [])
    }

    func testTappingAHabitTwiceTakesItBack() {
        var journal = Journal()
        journal.toggle(.stress, on: key(0))
        XCTAssertEqual(journal[key(0)].habits, [.stress])
        journal.toggle(.stress, on: key(0))
        XCTAssertEqual(journal[key(0)].habits, [])
        journal[key(0)].feeling = .ok
        XCTAssertEqual(journal[key(0)].summary, "OK · Nothing special")
    }

    func testLearnedPageSaysWhatIsStillMissing() {
        let state = LearnedState.make(history: nights(3, rested: 8, tired: 7), journal: Journal(), standardSleepNeed: 8,
                                      uses24Hour: true, calendar: calendar)
        XCTAssertEqual(state.items.count, 5)
        XCTAssertEqual(state.items[0].value, "8 h")
        XCTAssertEqual(state.items[0].note, "Still learning: 3 of 14 nights.")
    }
}
