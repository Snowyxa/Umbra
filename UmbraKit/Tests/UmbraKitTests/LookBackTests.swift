import XCTest
@testable import UmbraKit

final class LookBackTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func key(_ day: Int) -> DayKey { DayKey(year: 2026, month: 12, day: day) }
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func tennis(_ day: Int, strain: Double = 12, from hour: Int = 18, bpm: Int = 140) -> ActivitySummary {
        ActivitySummary(id: "t\(day)", kind: .tennis, start: at(day, hour), end: at(day, hour + 1, 30), strain: strain,
                        averageHeartRate: bpm, maxHeartRate: bpm + 30, calories: 600, wasAutoDetected: false)
    }

    /// 1–14 December: recovery 50 the first week and 70 the second, with one bad day on the 9th.
    private var history: [DaySummary] {
        (1...14).reversed().map { day in
            DaySummary(day: key(day), recovery: day == 9 ? 25 : day <= 7 ? 50 : 70, dayStrain: 10, sleepHours: 7.5, sleepNeedHours: 8,
                       hrv: 60, restingHeartRate: 52, activities: day % 4 == 0 ? [tennis(day)] : [])
        }
    }
    private func facts(_ question: String, today: DaySummary? = nil) -> String {
        LookBack.facts(for: question, today: today ?? DaySummary(day: key(15), recovery: 60, sleepHours: 7), history: history, calendar: calendar)
    }

    func testLowestDay() {
        XCTAssertEqual(facts("When was my recovery lowest?"),
                       "Lowest recovery of the 15 days recorded lately: 25% on Wednesday 9 December.")
        // Lower is better for resting heart rate, so the worst one is the highest.
        XCTAssertTrue(facts("What was my worst resting heart rate?").hasPrefix("Highest resting heart rate"))
        XCTAssertEqual(facts("When was my skin the best?"), "", "Nothing to look up")
    }

    func testThisWeekAgainstLastWeek() {
        // 9–15 December: 25, 70 × 5, 60. 2–8 December: 50 × 6, 70.
        let answer = facts("How was my recovery this week compared to last week?")
        XCTAssertEqual(answer, "Averages of the last 7 days, against the 7 days before:\nRecovery: 62%, was 53% (higher now).")
        let all = facts("How was this week compared to last week?")
        XCTAssertTrue(all.contains("Sleep: "))
        // The 12th against the 4th and 8th.
        XCTAssertTrue(all.contains("Workouts: 1, was 2."), all)
    }

    func testUnfinishedTodayIsLeftOutOfStrain() {
        let today = DaySummary(day: key(15), dayStrain: 0.5)
        XCTAssertTrue(facts("strain this week", today: today).contains("Strain: 10.0, was 10.0 (about the same)"))
        XCTAssertFalse(facts("What day had the lowest strain?", today: today).contains("0.5"))
    }

    func testTooFewDays() {
        XCTAssertEqual(LookBack.facts(for: "How was this week?", today: DaySummary(day: key(15), recovery: 60), history: [], calendar: calendar),
                       "Not enough days yet to compare.")
        XCTAssertEqual(LookBack.facts(for: "How was this week?", today: nil, history: [], calendar: calendar), "")
    }

    func testOneEarlierDay() {
        XCTAssertTrue(facts("How did I sleep on Wednesday?").hasPrefix("Wednesday 9 December: recovery 25%"))
        XCTAssertTrue(facts("What did I do yesterday?").hasPrefix("Monday 14 December"))
    }

    func testWhyNamesWhatWasDifferent() {
        let night = ActivitySummary(id: "s", kind: .sleep, start: at(15, 0, 30), end: at(15, 6), strain: 0,
                                    averageHeartRate: 58, maxHeartRate: 70, calories: 0, wasAutoDetected: true)
        let today = DaySummary(day: key(15), recovery: 30, sleepHours: 5.5, sleepNeedHours: 8, hrv: 45, restingHeartRate: 58, activities: [night])
        var days = history
        days[0] = DaySummary(day: key(14), recovery: 50, dayStrain: 17, sleepHours: 7.5, sleepNeedHours: 8, hrv: 60, restingHeartRate: 52,
                             activities: [tennis(14, strain: 16, from: 21)])
        let answer = LookBack.facts(for: "Why is my recovery so low?", today: today, history: days, calendar: calendar)
        for part in ["HRV 45 ms, usually 60", "resting heart rate 58, usually 52", "slept 5 h 30 min of the 8 h needed",
                     "yesterday was heavy, strain 17.0", "tennis ended 2 h before you fell asleep", "not proof"] {
            XCTAssertTrue(answer.contains(part), "\(part) in: \(answer)")
        }
        XCTAssertEqual(facts("Why does my knee hurt?"), "", "Pain has its own rules")
    }

    func testWorkoutAgainstYourUsualAndTheTarget() throws {
        let day = DaySummary(day: key(15), recovery: 50, dayStrain: 16, activities: [tennis(15, strain: 15)])
        let review = try XCTUnwrap(LookBack.review(day.activities[0], day: day, earlier: history, next: nil, isToday: true))
        XCTAssertEqual(review.lines, ["Strain 15.0: very hard for your heart.", "Harder than your usual tennis, which is around 12.0.",
                                      "Your day is now at 16.0, over the target of 8–12."],
                       "The usual 10–14, moved 2 down: the days bounced back from were light ones (strain 10)")
        XCTAssertEqual(review.tip, "Keep the rest of the day easy and go to bed on time.")

        let later = try XCTUnwrap(LookBack.review(day.activities[0], day: day, earlier: [], next: DaySummary(day: key(16), recovery: 80), isToday: false))
        XCTAssertTrue(later.lines.contains("The next morning your recovery was 80%."))
        XCTAssertNil(LookBack.review(tennis(15, strain: 0, bpm: 0), day: day, earlier: [], next: nil, isToday: true), "No heart rate, no story")
    }

    func testAsksForTheLatestWorkout() {
        XCTAssertTrue(facts("How was my last workout?").hasPrefix("Latest tennis, Saturday 12 December, 90 min:"))
        XCTAssertEqual(facts("How was my swimming?"), "No swimming in the last 15 days.")
    }

    func testOrdersAndAdviceAreLeftAlone() {
        for text in ["Set my alarm to 7:30", "put volleyball on tuesday", "What should I train this week?", "How can I jump higher?",
                     "What drills help my tennis serve?", "What's on this week?", "I played tennis on Monday",
                     "How did I sleep?", "What's my recovery?", "I slept from 23:30 to 7:15"] {
            XCTAssertEqual(facts(text), "", text)
        }
    }

    func testStaysShortEnoughForTheModel() {
        let everything = "Why was my worst and best recovery sleep hrv resting strain stress calories steps this week, how was tennis on monday and yesterday?"
        XCTAssertLessThanOrEqual(facts(everything).count, 1300)
    }

    func testLookBackSuggestionsReachIt() {
        for text in CompanionReply.suggestions where text.contains("last workout?") || text.contains("compared") || text.hasPrefix("Why") {
            XCTAssertNil(CoachCommand.parse(text), text)
            XCTAssertFalse(ActivityDialog.wantsToLog(text), text)
            XCTAssertNotEqual(facts(text), "", text)
        }
    }
}
