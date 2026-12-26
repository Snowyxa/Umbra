import XCTest
@testable import UmbraKit

final class ActivityKindTests: XCTestCase {
    private typealias Kind = ActivitySummary.Kind

    func testEveryKindIsComplete() {
        XCTAssertGreaterThan(Kind.allCases.count, 200, "WHOOP's list and Umbra's own")
        XCTAssertEqual(Set(Kind.allCases.map(\.title)).count, Kind.allCases.count, "No name twice")
        for kind in Kind.allCases {
            XCTAssertFalse(kind.symbol.isEmpty, kind.rawValue)
            XCTAssertTrue((0.9...12).contains(kind.met), kind.rawValue)
            XCTAssertEqual(Kind.find(in: kind.title), kind, kind.title)
            XCTAssertTrue(Kind.search(kind.title).contains(kind), kind.title)
        }
    }

    /// These are saved on phones: renaming one would turn old workouts into "Activity".
    func testOldNamesStay() throws {
        let old = ["sleep", "nap", "tennis", "padel", "volleyball", "weightlifting", "running", "walking", "biking", "cycling", "swimming",
                   "hiking", "football", "basketball", "yoga", "stretching", "activity"]
        XCTAssertEqual(Array(Kind.allCases.map(\.rawValue).prefix(old.count)), old)
        let kinds = try JSONDecoder().decode([Kind].self, from: Data(#"["tennis","somethingNewer"]"#.utf8))
        XCTAssertEqual(kinds, [.tennis, .activity], "From a newer Umbra")
    }

    func testOldActivitiesStillOpen() throws {
        let old = #"{"id":"a","kind":"weightlifting","start":0,"end":3600,"strain":9,"averageHeartRate":110,"maxHeartRate":150,"calories":300,"wasAutoDetected":false}"#
        let activity = try JSONDecoder().decode(ActivitySummary.self, from: Data(old.utf8))
        XCTAssertNil(activity.focus)
        XCTAssertEqual(activity.kind, .weightlifting)
    }

    func testFindsThemInASentence() {
        XCTAssertEqual(Kind.find(in: "played table tennis with Tom"), .tableTennis)
        XCTAssertEqual(Kind.find(in: "sprint training from 5 to 6"), .sprintTraining)
        XCTAssertEqual(Kind.find(in: "15 min ice bath"), .iceBath)
        XCTAssertEqual(Kind.find(in: "I went climbing"), .rockClimbing)
        XCTAssertEqual(Kind.find(in: "Track & Field"), .trackAndField)
        XCTAssertEqual(Kind.find(in: "Cooking"), .cooking)
        XCTAssertNil(Kind.find(in: "I'm cooking pasta tonight"), "Only when that's all you say")
        XCTAssertEqual(Kind.find(in: "my gym workout"), .weightlifting)
        XCTAssertEqual(Kind.find(in: "a workout"), .activity)
    }

    func testSearch() {
        XCTAssertEqual(Kind.search("box"), [.boxFitness, .boxing, .kickboxing])
        XCTAssertEqual(Kind.search("gym").first, .gymnastics)
        XCTAssertTrue(Kind.search("gym").contains(.weightlifting))
        XCTAssertEqual(Kind.search("voetbal"), [.football])
        XCTAssertEqual(Kind.search(" ").count, Kind.allCases.count)
        XCTAssertTrue(Kind.search("qqq").isEmpty)
    }
}

final class GymFocusTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private let today = DayKey(year: 2026, month: 12, day: 18)

    private func gym(_ day: Int, _ focus: [GymFocus]?) -> ActivitySummary {
        let start = TestSupport.date(2026, 12, day, 18, 0)
        return ActivitySummary(id: "gym-\(day)", kind: .weightlifting, start: start, end: start.addingTimeInterval(3600), strain: 0,
                               averageHeartRate: 0, maxHeartRate: 0, calories: 0, wasAutoDetected: false, focus: focus)
    }

    private func texts(_ sessions: [ActivitySummary]) -> [String] {
        GymFocus.lastTimes(sessions, today: today, calendar: calendar).map { "\($0.focus.title) \($0.text)" }
    }

    func testDaysSinceTheLongestAgoFirst() {
        XCTAssertEqual(texts([gym(10, [.chest]), gym(15, [.chest, .arms]), gym(12, [.lower]), gym(17, [.back]), gym(18, [.core])]),
                       ["Lower 6 days ago", "Chest 3 days ago", "Arms 3 days ago", "Back yesterday", "Core today"])
    }

    func testUpperAndFullBodyCountForTheirParts() {
        XCTAssertEqual(texts([gym(10, [.chest]), gym(16, [.upper])]), ["Upper 2 days ago", "Chest 2 days ago"])
        XCTAssertEqual(texts([gym(10, [.lower]), gym(17, [.fullBody])]), ["Lower yesterday", "Full body yesterday"])
        XCTAssertEqual(texts([gym(10, [.upper]), gym(17, [.chest])]), ["Upper 8 days ago", "Chest yesterday"], "Chest alone isn't all of it")
    }

    func testNothingMarkedShowsNothing() {
        XCTAssertTrue(texts([gym(17, nil), gym(16, [])]).isEmpty)
    }

    func testGuidedWorkoutsAreMarkedForYou() {
        for workout in TrainingLibrary.workouts where workout.id != "prehab" {
            XCTAssertNotNil(GymFocus.trained(by: workout.id), workout.title)
        }
    }

    func testMarksSurviveSavingAndMakeADayFresh() throws {
        let marked = gym(17, [.chest, .arms])
        XCTAssertEqual(try JSONDecoder().decode(ActivitySummary.self, from: JSONEncoder().encode(marked)), marked)
        let day = DayKey(year: 2026, month: 12, day: 17)
        XCTAssertNotEqual(SavedDays.stamp(of: ActivityLog(manual: [marked]), around: day, calendar: calendar),
                          SavedDays.stamp(of: ActivityLog(manual: [gym(17, nil)]), around: day, calendar: calendar))
    }
}
