import XCTest
@testable import UmbraKit

final class ActivityLabelerTests: XCTestCase {
    let calendar = TestSupport.calendar
    let settings = ActivityLabeler.Settings(restingHeartRate: 55, maxHeartRate: 195)

    func session(_ kind: ActivitySummary.Kind, day: Int, hour: Int, minute: Int = 0, minutes: Int,
                 average: Int, max: Int, auto: Bool = false) -> ActivitySummary {
        let start = TestSupport.date(2026, 12, day, hour, minute)
        return ActivitySummary(id: "\(kind)-\(day)-\(hour)", kind: kind, start: start,
                               end: start.addingTimeInterval(Double(minutes) * 60), strain: 12,
                               averageHeartRate: average, maxHeartRate: max, calories: 600, wasAutoDetected: auto)
    }

    /// Saturday 19 Dec, 10:30–11:50, tennis-like heart rate.
    var detectedSaturday: ActivitySummary {
        session(.activity, day: 19, hour: 10, minute: 30, minutes: 80, average: 138, max: 172, auto: true)
    }

    /// Tennis on the three Saturdays before: 28 Nov, 5 Dec, 12 Dec, 10:00–11:30.
    var saturdayTennis: [ActivitySummary] {
        [(11, 28), (12, 5), (12, 12)].map { month, day in
            let start = TestSupport.date(2026, month, day, 10)
            return ActivitySummary(id: "tennis-\(month)-\(day)", kind: .tennis, start: start,
                                   end: start.addingTimeInterval(90 * 60), strain: 12,
                                   averageHeartRate: 140, maxHeartRate: 175, calories: 600, wasAutoDetected: false)
        }
    }

    func label(_ examples: [ActivitySummary], plan: WeekPlan = .empty) -> ActivitySummary.Kind {
        ActivityLabeler.label([detectedSaturday], examples: examples, plan: plan, settings: settings, calendar: calendar)[0].kind
    }

    func testNothingToLearnFromStaysGeneric() {
        XCTAssertEqual(label([]), .activity)
    }

    func testLearnsTennisFromPastSaturdays() {
        XCTAssertEqual(label(saturdayTennis), .tennis)
    }

    func testOneExampleIsNotEnough() {
        XCTAssertEqual(label([saturdayTennis[0]]), .activity)
    }

    func testPlanAloneIsNotEnoughButPlanPlusOneExampleIs() {
        let plan = WeekPlan(days: [6: [PlannedSession(kind: .tennis, minutes: 120)]])
        XCTAssertEqual(label([], plan: plan), .activity)
        XCTAssertEqual(label([saturdayTennis[0]], plan: plan), .tennis)
    }

    func testPlanIgnoredWhenLengthDoesNotFit() {
        let plan = WeekPlan(days: [6: [PlannedSession(kind: .gym, minutes: 300)]])
        XCTAssertEqual(label([saturdayTennis[0]], plan: plan), .activity)
    }

    func testGuessesBestFirst() {
        let runs = saturdayTennis.prefix(1).map { var copy = $0; copy.kind = .running; return copy }
        let guesses = ActivityLabeler.guesses(for: detectedSaturday, examples: saturdayTennis + runs, plan: .empty, settings: settings, calendar: calendar)
        XCTAssertEqual(guesses.map(\.kind), [.tennis, .running])
        XCTAssertGreaterThan(guesses[0].confidence, guesses[1].confidence)
    }

    /// The answers you give are the examples: two boxing evenings, and the third is named by itself.
    func testLearnsAnyActivityFromYourAnswers() {
        var log = ActivityLog()
        let sessions = [3, 10, 17].map { session(.activity, day: $0, hour: 19, minutes: 60, average: 150, max: 185, auto: true) }
        for found in sessions.prefix(2) {
            var named = found
            named.kind = .boxing
            log.update(found, to: named)
        }
        let third = ActivityLabeler.label([sessions[2]], examples: log.manual, plan: .empty, settings: settings, calendar: calendar)[0]
        XCTAssertEqual(third.kind, .boxing)
        XCTAssertEqual(log.merged(with: Array(sessions.prefix(2))).map(\.kind), [.boxing, .boxing], "The found ones don't come back")
    }

    func testMixedHistoryStaysGeneric() {
        let running = saturdayTennis.map { var copy = $0; copy.kind = .running; return copy }
        XCTAssertEqual(label(saturdayTennis + running), .activity)
    }

    func testDifferentSessionsDoNotVote() {
        // Tuesday evening short hard runs look nothing like a long Saturday morning session.
        let runs = [1, 8, 15].map { session(.running, day: $0, hour: 19, minutes: 30, average: 170, max: 190) }
        XCTAssertEqual(label(runs), .activity)
    }

    func testSleepAndManualEntriesAreLeftAlone() {
        let manual = session(.activity, day: 19, hour: 10, minute: 30, minutes: 80, average: 138, max: 172, auto: false)
        let result = ActivityLabeler.label([manual], examples: saturdayTennis, plan: .empty, settings: settings, calendar: calendar)
        XCTAssertEqual(result[0].kind, .activity)
        XCTAssertFalse(ActivityLabeler.isSport(.sleep))
        XCTAssertFalse(ActivityLabeler.isSport(.activity))
        XCTAssertTrue(ActivityLabeler.isSport(.tennis))
    }

    func testFutureExamplesAreIgnored() {
        let later = [20, 21, 22].map { session(.tennis, day: $0, hour: 10, minutes: 90, average: 140, max: 175) }
        XCTAssertEqual(label(later), .activity)
    }
}
