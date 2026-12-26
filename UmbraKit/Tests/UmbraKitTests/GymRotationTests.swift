import XCTest
@testable import UmbraKit

/// The order of your gym days, and the session you're in.
final class GymRotationTests: XCTestCase {
    private let calendar = TestSupport.calendar
    /// A Saturday.
    private let today = DayKey(year: 2026, month: 12, day: 26)
    private func day(_ back: Int) -> DayKey { today.adding(days: -back, calendar: calendar) }

    private func log(_ sessions: [(back: Int, lifts: [String])]) -> StrengthLog {
        var log = StrengthLog()
        for session in sessions {
            for lift in session.lifts { for _ in 0..<3 { log.add(.init(kg: 20, reps: 10), of: lift, on: day(session.back)) } }
        }
        return log
    }

    private func rotation(_ log: StrengthLog = StrengthLog(), _ workouts: [ActivitySummary] = []) -> GymRotation {
        GymRotation.make(log: log, workouts: workouts, today: today, calendar: calendar)
    }

    private func workout(_ back: Int, _ kind: ActivitySummary.Kind = .weightlifting, _ focus: [GymFocus]? = nil) -> ActivitySummary {
        let start = day(back).startDate(in: calendar).addingTimeInterval(17 * 3600)
        return ActivitySummary(id: "\(kind.rawValue)-\(back)", kind: kind, start: start, end: start.addingTimeInterval(3600), strain: 0,
                               averageHeartRate: 0, maxHeartRate: 0, calories: 0, wasAutoDetected: true, focus: focus)
    }

    private let chest = ["bench-press", "cable-fly", "triceps-pushdown"]
    private let back = ["lat-pulldown", "biceps-curl"]
    private let shoulders = ["rear-delt-fly", "lateral-raise", "wrist-curl"]

    // MARK: The order

    func testANewPersonStartsWithThreeDays() {
        XCTAssertEqual(rotation().days.map(\.title), ["Chest + triceps", "Back + biceps", "Shoulders + rear delts"])
        XCTAssertEqual(rotation().days[0].lastText, "First time")
        for focus in GymFocus.allCases {
            XCTAssertTrue(GymRotation.starterLifts(focus).allSatisfy { LiftLibrary.lift($0) != nil }, focus.title)
        }
    }

    func testTheLongestAgoIsNext() {
        let result = rotation(log([(5, chest), (3, back), (1, shoulders)]))
        XCTAssertEqual(result.days.map(\.focus), [.chest, .back, .shoulders])
        XCTAssertEqual(result.days.map(\.lastText), ["Last time 5 days ago", "Last time 3 days ago", "Last time yesterday"])
    }

    func testASkippedDayStaysNextAndAnotherOrderIsFine() {
        XCTAssertEqual(rotation(log([(20, chest), (18, back), (16, shoulders)])).days.first?.focus, .chest, "Two weeks ill: same place")
        XCTAssertEqual(rotation(log([(9, chest), (7, back), (5, shoulders), (2, back)])).days.map(\.focus), [.chest, .shoulders, .back])
    }

    func testDoneTodayGoesToTheBack() {
        let result = rotation(log([(7, chest), (5, back), (3, shoulders), (0, chest)]))
        XCTAssertEqual(result.days.map(\.focus), [.back, .shoulders, .chest])
        XCTAssertEqual(result.titles[today], "Chest + triceps")
    }

    func testMarkedWorkoutsCountToo() {
        let result = rotation(StrengthLog(), [workout(4, .weightlifting, [.chest, .arms]), workout(2, .weightlifting, [.back]), workout(1, .tennis)])
        XCTAssertEqual(result.days.map(\.focus), [.shoulders, .chest, .back], "Never done comes first")
        XCTAssertEqual(result.titles[day(4)], "Chest + arms")
        XCTAssertEqual(result.days.last?.title, "Back", "Only what you marked, no biceps made up")
    }

    func testItLearnsYourOwnDaysAndForgetsAOneOff() {
        let legs = ["squat", "leg-press"]
        let own = rotation(log([(12, chest + back), (10, legs), (8, chest + back), (6, legs), (4, chest + back), (2, legs), (1, ["wood-chop"])]))
        XCTAssertEqual(Set(own.days.map(\.focus)), [.chest, .lower], "Not the standard three, and not the one core session")
        XCTAssertEqual(own.days.map(\.title).first, "Chest + back + biceps")
    }

    func testTheNameFollowsWhatYouDo() {
        let old = shoulders, new = ["rear-delt-fly", "lateral-raise"]
        func title(_ sessions: [(back: Int, lifts: [String])]) -> String? { rotation(log(sessions)).days.first { $0.focus == .shoulders }?.title }
        XCTAssertEqual(title([(14, old), (7, old)]), "Shoulders + rear delts + forearms")
        XCTAssertEqual(title([(21, old), (14, old), (7, new)]), "Shoulders + rear delts + forearms", "Left out once")
        XCTAssertEqual(title([(21, old), (14, new), (7, new)]), "Shoulders + rear delts", "Left out twice")
        let told = rotation(StrengthLog(), [workout(3, .weightlifting, [.shoulders, .rearDelts, .forearms])])
        XCTAssertEqual(told.titles[day(3)], "Shoulders + rear delts + forearms")
        XCTAssertEqual(told.days.first { $0.focus == .shoulders }?.daysAgo, 3)
    }

    func testAnotherWayOfTrainingReplacesTheOldDays() {
        let before: [(back: Int, lifts: [String])] = [(38, chest), (36, back), (34, shoulders), (31, chest), (29, back), (27, shoulders)]
        let upper = ["bench-press", "pull-up", "pike-push-up"], legs = ["pistol-squat"]
        let since: [(back: Int, lifts: [String])] = [(20, upper), (17, legs), (13, upper), (10, legs), (6, upper), (3, legs)]
        XCTAssertTrue(rotation(log(before + since.prefix(3))).days.contains { $0.focus == .chest }, "Too early to tell")
        XCTAssertEqual(rotation(log(before + since)).days.map(\.focus), [.upper, .lower])
    }

    func testAMixedSessionIsUpperOrFullBody() {
        XCTAssertEqual(GymRotation.focus(of: [.chest: 3, .back: 3, .shoulders: 3]), .upper)
        XCTAssertEqual(GymRotation.focus(of: [.chest: 3, .back: 3, .lower: 3]), .fullBody)
        XCTAssertEqual(GymRotation.focus(of: [.shoulders: 6, .chest: 3, .arms: 9]), .shoulders, "Arms go along with a day")
        XCTAssertEqual(GymRotation.focus(of: [.arms: 3]), .arms)
        XCTAssertNil(GymRotation.focus(of: [:]))
    }

    func testExercisesComeFromYourLastTimes() {
        let result = rotation(log([(21, ["pec-deck"] + chest), (14, ["dip", "bench-press"]), (7, ["bench-press", "skull-crusher"]), (0, ["bench-press"])]))
        let day = result.days.first { $0.focus == .chest }
        XCTAssertEqual(day?.lifts, ["bench-press", "skull-crusher", "dip", "pec-deck", "cable-fly", "triceps-pushdown"],
                       "Today doesn't change the list while you're busy")
        let short = rotation(log([(28, ["pec-deck", "bench-press"]), (21, ["bench-press"]), (14, ["bench-press"]), (7, ["bench-press"])]))
        XCTAssertEqual(short.days.first { $0.focus == .chest }?.lifts, ["bench-press"], "Left out three times: gone")
    }

    // MARK: The session you're in

    func testASessionStartsAndEndsWithYourSets() {
        let opened = Date(timeIntervalSince1970: 1_798_300_000)
        var gym = ActiveGym(focus: .chest, day: today, opened: opened, firstSet: opened.addingTimeInterval(300))
        XCTAssertEqual(gym.start, opened)
        XCTAssertEqual(ActiveGym(focus: .chest, day: today, opened: opened, firstSet: opened.addingTimeInterval(7200)).start, opened.addingTimeInterval(6300))
        gym.lastSet = opened.addingTimeInterval(3600)
        XCTAssertEqual(gym.end(finishedAt: opened.addingTimeInterval(3700)), opened.addingTimeInterval(3700))
        XCTAssertEqual(gym.end(finishedAt: opened.addingTimeInterval(9000)), opened.addingTimeInterval(4200), "Forgot to tap Finish")
        XCTAssertTrue(gym.isGoing(at: opened.addingTimeInterval(4000)))
        XCTAssertFalse(gym.isGoing(at: opened.addingTimeInterval(5 * 3600)))
    }

    func testPlainGymIsYourNextGymDay() {
        XCTAssertEqual(WeekPlan.sessions(from: "gym").first?.kind, .gym)
        XCTAssertNil(WeekPlan.sessions(from: "gym").first?.workoutID)
        XCTAssertEqual(WeekPlan.sessions(from: "gym full").first?.workoutID, "full-athletic")
    }
}
