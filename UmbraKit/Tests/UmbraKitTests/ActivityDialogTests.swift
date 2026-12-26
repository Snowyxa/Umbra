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

    // MARK: What you trained

    func testReadsTheMusclesYouName() {
        let cases: [(String, [GymFocus])] = [
            ("I did shoulders, rear delts and forearms", [.shoulders, .rearDelts, .forearms]), ("back and biceps", [.back, .biceps]),
            ("trained back from 5 to 6", [.back]), ("it was chest, not shoulders", [.chest]), ("it was back, not rear delts", [.back]),
            ("push day", [.chest, .shoulders, .triceps]), ("upper body and abs", [.upper, .core]),
            ("I came back home", []), ("I did something to my shoulder", []), ("I lifted but my lower back hurts", []),
            ("trained chest, my legs were tired", [.chest]), ("calisthenics", [])
        ]
        for (text, parts) in cases { XCTAssertEqual(GymFocus.find(in: text), parts, text) }
    }

    private let said = "yes, I did an activity, I trained for like 2 hours, I did weightlifting and I did a shoulder workout"

    private func workout(_ hour: Int, minutes: Int, _ kind: ActivitySummary.Kind = .activity, auto: Bool = true, focus: [GymFocus]? = nil) -> ActivitySummary {
        ActivitySummary(id: "\(hour)", kind: kind, start: date(17, hour), end: date(17, hour).addingTimeInterval(Double(minutes) * 60), strain: 10,
                        averageHeartRate: 120, maxHeartRate: 160, calories: 0, wasAutoDetected: auto, focus: focus)
    }

    func testAToldWorkoutIsTheOneUmbraFound() {
        XCTAssertTrue(ActivityDialog.wantsToLog(said))
        XCTAssertTrue(ActivityDialog.wantsToLog("I did biceps today"))
        XCTAssertFalse(ActivityDialog.wantsToLog("I did something to my shoulder"))
        XCTAssertFalse(ActivityDialog.mentionsClock(said), "Only how long, so the AI can't make up when")
        XCTAssertTrue(ActivityDialog.mentionsClock("from 5 for 2 hours"))
        let draft = ActivityDialog.read(said, expecting: nil)
        XCTAssertEqual(draft.kind, .weightlifting)
        XCTAssertEqual(draft.durationMinutes, 120)
        XCTAssertEqual(draft.focus, [.shoulders])
        XCTAssertEqual(ActivityPicker.meant(by: draft, in: [workout(8, minutes: 30), workout(17, minutes: 112)])?.id, "17")
        XCTAssertEqual(ActivityPicker.meant(by: draft, in: [workout(17, minutes: 112, .weightlifting, auto: false)])?.id, "17", "Your own, without muscles")
        XCTAssertNil(ActivityPicker.meant(by: draft, in: [workout(10, minutes: 110), workout(17, minutes: 112)]), "Two it can be: ask")
        XCTAssertNil(ActivityPicker.meant(by: draft, in: [workout(17, minutes: 115, .tennis)]), "That was tennis")
        XCTAssertNil(ActivityPicker.meant(by: draft, in: [workout(17, minutes: 112, .weightlifting, auto: false, focus: [.chest])]), "Another session")
    }

    func testMusclesStayWhileTheRestIsAsked() {
        let draft = ActivityDialog.read("i trained rear delts today", expecting: nil).merged(with: ActivityDialog.read("5pm", expecting: .start))
        XCTAssertEqual(draft.focus, [.rearDelts])
        XCTAssertEqual(draft.start?.hour, 17)
        XCTAssertTrue(ActivityDialog.read("yesterday I trained chest", expecting: nil).wasYesterday)
    }

    func testAWorkoutIsProcessingUntilNothingCanBeAdded() {
        let found = workout(17, minutes: 60)
        XCTAssertTrue(ActivityDetector.isProcessing(found, dataUntil: date(17, 18, 5), now: date(17, 18, 5)))
        XCTAssertFalse(ActivityDetector.isProcessing(found, dataUntil: date(17, 18, 16), now: date(17, 18, 16)), "A longer rest is the end")
        XCTAssertFalse(ActivityDetector.isProcessing(found, dataUntil: date(17, 18, 5), now: date(17, 19, 5)), "The band came off")
        XCTAssertFalse(ActivityDetector.isProcessing(workout(17, minutes: 60, auto: false), dataUntil: date(17, 18), now: date(17, 18)))
    }

    func testArmsIsOnForBiceps() {
        var focus: Set<GymFocus> = [.back, .biceps]
        XCTAssertTrue(focus.has(.arms))
        focus.togglePart(.arms)
        XCTAssertEqual(focus, [.back])
    }
}
