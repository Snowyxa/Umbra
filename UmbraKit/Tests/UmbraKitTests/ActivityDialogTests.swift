import XCTest
@testable import UmbraKit

final class ActivityDialogTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func clock(_ d: Date) -> String {
        let c = calendar.dateComponents([.day, .hour, .minute], from: d)
        return String(format: "%02d %02d:%02d", c.day!, c.hour!, c.minute!)
    }

    // MARK: Spotting a log request

    func testSpotsLogRequests() {
        XCTAssertTrue(ActivityDialog.wantsToLog("Could you please log that I did an activity around 5 pm and it was a gym workout"))
        XCTAssertTrue(ActivityDialog.wantsToLog("can you add an activity i did today? i worked out in the gym for about 2h"))
        XCTAssertTrue(ActivityDialog.wantsToLog("I played tennis for 2 hours"))
        XCTAssertTrue(ActivityDialog.wantsToLog("I slept from 23:30 to 7:15"))
        XCTAssertTrue(ActivityDialog.wantsToLog("went for a run at 7am"))
    }

    func testLeavesQuestionsAndChatAlone() {
        XCTAssertFalse(ActivityDialog.wantsToLog("How did I sleep?"))
        XCTAssertFalse(ActivityDialog.wantsToLog("I slept badly"))
        XCTAssertFalse(ActivityDialog.wantsToLog("delete my last nap"))
        XCTAssertFalse(ActivityDialog.wantsToLog("what was my strain yesterday"))
        XCTAssertFalse(ActivityDialog.wantsToLog("set my alarm to 7:30"))
    }

    // MARK: Reading

    func testReadsKindAndStartFromTheScreenshotMessage() {
        let draft = ActivityDialog.read("Could you please log that I did an activity around 5 pm and it was a gym workout", expecting: nil)
        XCTAssertEqual(draft.kind, .weightlifting)
        XCTAssertEqual(draft.start, ClockTime(hour: 17, minute: 0, isExact: true))
        XCTAssertNil(draft.end)
        XCTAssertNil(draft.durationMinutes)
    }

    func testReadsDurations() {
        let cases: [(String, Int)] = [
            ("for about 2h", 120), ("2 hours", 120), ("an hour and a half", 90), ("half an hour", 30),
            ("1h30", 90), ("90 min", 90), ("1.5 hours", 90), ("two hours", 120), ("for 45 minutes", 45)
        ]
        for (text, minutes) in cases {
            XCTAssertEqual(ActivityDialog.read(text, expecting: nil).durationMinutes, minutes, text)
        }
    }

    func testClockTimesWithHIsNotADuration() {
        let draft = ActivityDialog.read("tennis from 17h30 until 19h", expecting: nil)
        XCTAssertNil(draft.durationMinutes)
        XCTAssertEqual(draft.start?.hour, 17)
        XCTAssertEqual(draft.start?.minute, 30)
        XCTAssertEqual(draft.end?.hour, 19)
    }

    func testBareAnswersFillTheQuestionAsked() {
        XCTAssertEqual(ActivityDialog.read("5", expecting: .start).start?.hour, 5)
        XCTAssertEqual(ActivityDialog.read("2", expecting: .length).durationMinutes, 120)
        XCTAssertEqual(ActivityDialog.read("about 45", expecting: .length).durationMinutes, 45)
        XCTAssertEqual(ActivityDialog.read("19:00", expecting: .length).end?.hour, 19)
        XCTAssertEqual(ActivityDialog.read("until 7", expecting: .length).end?.hour, 7)
    }

    func testIgnoresNumbersThatAreNotTimes() {
        let draft = ActivityDialog.read("I did 5 sets of squats", expecting: nil)
        XCTAssertNil(draft.start)
        XCTAssertNil(draft.end)
    }

    // MARK: Asking and finishing

    func testAsksOnlyForWhatIsMissing() {
        let now = date(17, 1, 38)
        var draft = ActivityDialog.read("Could you please log that I did an activity around 5 pm and it was a gym workout", expecting: nil)
        XCTAssertEqual(ActivityDialog.next(draft, now: now, calendar: calendar), .ask(.length), "Has what and when; only the length is missing")

        draft = draft.merged(with: ActivityDialog.read("about 2 hours", expecting: .length))
        guard case let .done(kind, start, end) = ActivityDialog.next(draft, now: now, calendar: calendar) else {
            return XCTFail("Should be complete")
        }
        XCTAssertEqual(kind, .weightlifting)
        XCTAssertEqual(clock(start), "16 17:00")
        XCTAssertEqual(clock(end), "16 19:00")
    }

    func testAsksWhenStartIsMissing() {
        let draft = ActivityDialog.read("can you add an activity i did today? i worked out in the gym for about 2h", expecting: nil)
        XCTAssertEqual(draft.durationMinutes, 120)
        XCTAssertEqual(ActivityDialog.next(draft, now: date(17, 1, 38), calendar: calendar), .ask(.start))
    }

    func testVagueKindIsAskedOnce() {
        var draft = ActivityDialog.read("log a workout from 6 to 7pm", expecting: nil)
        XCTAssertEqual(ActivityDialog.next(draft, now: date(17, 21), calendar: calendar), .ask(.kind))
        draft.askedKind = true
        draft = draft.merged(with: ActivityDialog.read("just a workout", expecting: .kind))
        guard case let .done(kind, start, end) = ActivityDialog.next(draft, now: date(17, 21), calendar: calendar) else {
            return XCTFail("Accepts a vague kind after asking once")
        }
        XCTAssertEqual(kind, .activity)
        XCTAssertEqual(clock(start), "17 18:00", "'6 to 7pm' means 18:00")
        XCTAssertEqual(clock(end), "17 19:00")
    }

    func testAmbiguousHourPicksTheMostRecentPast() {
        // "5" said in the evening at 21:00 means 17:00 today, not 5 in the morning.
        let draft = ActivityDraft(kind: .running, start: ClockTime(hour: 5, minute: 0, isExact: false), durationMinutes: 30)
        guard case let .done(_, start, _) = ActivityDialog.next(draft, now: date(17, 21), calendar: calendar) else { return XCTFail() }
        XCTAssertEqual(clock(start), "17 17:00")
    }

    func testSleepAcrossMidnight() {
        let draft = ActivityDialog.read("I slept from 23:30 to 7:15", expecting: nil)
        guard case let .done(kind, start, end) = ActivityDialog.next(draft, now: date(17, 9), calendar: calendar) else { return XCTFail() }
        XCTAssertEqual(kind, .sleep)
        XCTAssertEqual(clock(start), "16 23:30")
        XCTAssertEqual(clock(end), "17 07:15")
    }

    func testSleepQuestionsSoundRight() {
        XCTAssertEqual(ActivityDialog.Question.start.text(for: .sleep), "What time did you fall asleep?")
        XCTAssertEqual(ActivityDialog.Question.length.text(for: .weightlifting), "How long did it last? Or tell me when you finished.")
    }

    func testCancel() {
        XCTAssertTrue(ActivityDialog.isCancel("never mind"))
        XCTAssertFalse(ActivityDialog.isCancel("2 hours"))
    }

    func testMentionsTime() {
        XCTAssertFalse(ActivityDialog.mentionsTime("i had a workout yesterday in the gym"))
        XCTAssertFalse(ActivityDialog.mentionsTime("I played tennis"))
        XCTAssertTrue(ActivityDialog.mentionsTime("around 5 pm"))
        XCTAssertTrue(ActivityDialog.mentionsTime("for two hours"))
        XCTAssertTrue(ActivityDialog.mentionsTime("half an hour"))
        XCTAssertTrue(ActivityDialog.mentionsTime("17:00"))
    }

    func testLegDayIsALiftingSessionToLog() {
        XCTAssertTrue(ActivityDialog.wantsToLog("i trained legs today"))
        XCTAssertEqual(ActivityDialog.read("i trained legs today", expecting: nil).kind, .weightlifting)
        XCTAssertEqual(ActivitySummary.Kind.find(in: "chest day at the gym"), .weightlifting)
    }
}
