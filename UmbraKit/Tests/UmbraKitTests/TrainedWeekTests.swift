import XCTest
@testable import UmbraKit

final class TrainedWeekTests: XCTestCase {
    private func activity(_ kind: ActivitySummary.Kind, _ minutes: Double, at start: Double = 0, auto: Bool = false) -> ActivitySummary {
        let begin = Date(timeIntervalSince1970: 1_700_000_000 + start * 3600)
        return ActivitySummary(id: "\(kind.rawValue)-\(start)", kind: kind, start: begin, end: begin.addingTimeInterval(minutes * 60),
                               strain: 0, averageHeartRate: 0, maxHeartRate: 0, calories: 0, wasAutoDetected: auto)
    }

    func testCountsWorkoutsOnly() {
        let week = TrainedWeek([
            1: [activity(.sleep, 480), activity(.weightlifting, 70, at: 10)],
            2: [activity(.stretching, 10, at: 30), activity(.biking, 20, at: 32, auto: true)],
            3: [activity(.tennis, 120, at: 55, auto: true), activity(.biking, 60, at: 58)]
        ])
        XCTAssertEqual(week.workouts.map(\.kind), [.biking, .tennis, .weightlifting], "Newest first, your own bike ride counts")
        XCTAssertEqual(week.minutes(on: 2), 0)
        XCTAssertEqual(week.minutes(on: 7), 0)
        XCTAssertEqual(week.text, "3 workouts · 4 h 10 min")
        XCTAssertEqual(TrainedWeek([:]).text, "Nothing logged yet")
        XCTAssertEqual(TrainedWeek([1: [activity(.running, 45)]]).text, "1 workout · 45 min")
    }

    func testShortcutsFollowWhatYouDo() {
        XCTAssertEqual(WorkoutShortcuts.kinds(logged: [], plan: .empty), [.weightlifting, .running, .cycling])
        XCTAssertEqual(WorkoutShortcuts.kinds(logged: [], plan: .starter), [.tennis, .weightlifting, .running])
        let volleyball = (0..<4).map { activity(.volleyball, 90, at: Double($0) * 24) }
        XCTAssertEqual(WorkoutShortcuts.kinds(logged: volleyball, plan: .starter), [.volleyball, .tennis, .weightlifting])
    }

    func testEverySportOnceAndYoursFirst() {
        let all = WorkoutShortcuts.all(logged: [activity(.padel, 60), activity(.stretching, 10)], plan: .empty)
        XCTAssertEqual(Array(all.prefix(4)), [.padel, .weightlifting, .running, .cycling])
        XCTAssertEqual(all.last, .activity)
        XCTAssertEqual(all.count, Set(all).count)
        XCTAssertEqual(Set(all), Set(ActivitySummary.Kind.allCases).subtracting([.sleep, .nap, .stretching]))
    }

    func testWeekTitles() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        let monday = DayKey(year: 2026, month: 11, day: 30)
        func title(_ ago: Int) -> String {
            TrainedWeek.title(weeksAgo: ago, monday: monday, calendar: calendar, locale: Locale(identifier: "en_GB"))
        }
        XCTAssertEqual(title(0), "This week")
        XCTAssertEqual(title(1), "Last week")
        XCTAssertEqual(title(3), "30 Nov – 6 Dec")
    }

    func testInjuriesAreOffUntilSwitchedOnAndTheLogIsKept() throws {
        XCTAssertFalse(AppSettings().injuriesEnabled)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"bodyChecksEnabled":true}"#.utf8))
        XCTAssertFalse(old.injuriesEnabled, "Also after an update")
        var care = TrainingCare()
        care.profile.sessionMinutes = 45
        care.injuries = [Injury(area: .knee, pain: 5, at: Date(timeIntervalSince1970: 1_700_000_000))]
        XCTAssertTrue(care.following(injuries: false).activeInjuries.isEmpty)
        XCTAssertEqual(care.following(injuries: false).profile, care.profile)
        XCTAssertEqual(care.following(injuries: true), care)
    }

    func testSuggestedLength() {
        let logged = [activity(.tennis, 95, at: 1), activity(.tennis, 80, at: 50)]
        XCTAssertEqual(WorkoutShortcuts.minutes(for: .tennis, logged: logged, today: []), 80, "As long as last time")
        XCTAssertEqual(WorkoutShortcuts.minutes(for: .tennis, logged: logged, today: WeekPlan.starter.sessions(on: 6)), 120, "The plan wins")
        XCTAssertEqual(WorkoutShortcuts.minutes(for: .running, logged: logged, today: []), 60)
    }

    func testWithoutAPlanTodayOnlySaysHowHard() {
        func headline(_ recovery: Double?, strain: Double? = nil) -> String {
            TrainingDay.make(weekday: 2, plan: .empty, recovery: recovery, yesterdayStrain: strain).headline
        }
        XCTAssertEqual(headline(20), "Take it easy")
        XCTAssertEqual(headline(50), "Steady day")
        XCTAssertEqual(headline(nil), "Steady day")
        XCTAssertEqual(headline(80), "Ready to push")
        XCTAssertEqual(headline(80, strain: 18), "Steady day")
        XCTAssertNil(TrainingDay.make(weekday: 2, plan: .empty, recovery: 50, yesterdayStrain: nil).coolDown)
    }

    func testShoppingIsOffUntilSwitchedOn() throws {
        XCTAssertFalse(AppSettings().shoppingEnabled)
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"kitchenEnabled":true}"#.utf8))
        XCTAssertFalse(old.shoppingEnabled, "Also after an update")
        XCTAssertTrue(old.kitchenEnabled)
    }
}
