import XCTest
@testable import UmbraKit

/// The first six are long and messy on purpose, like dictated messages. The small model made "15 minutes from the end" out of "15 minutes earlier".
final class ActivityFixTests: XCTestCase {
    private let calendar = TestSupport.calendar
    private var now: Date { at(18, 45) }

    private func at(_ hour: Int, _ minute: Int) -> Date { TestSupport.date(2026, 3, 10, hour, minute) }

    private let earlierOrNot = "Uh, can you look at my workout in the log? I did, uh, chest and triceps, as well as abs. But can you see if the workout didn't begin a bit earlier? I think the workout started a bit late in there."
    private let aBitEarlier = "Uh, okay, the end time it has now is fine, the weightlifting. The start time, I guess, was a bit earlier. It was maybe 15 minutes earlier or so."
    private let misunderstood = "No, that's not correct. The weightlifting session was a lot longer than that. It was, it was from, I think you misunderstood me. I meant the start time of that activity, the start time should have been 15 minutes earlier, not 15 minutes from the end."
    private let wayEarlier = "No, this is not correct. The weightlifting started much earlier. You changed the first time, which you shouldn't have done."
    private let dictated = "Uh, the session was about an hour and 30 to an hour and 35 minutes long, and the end time was one hour. No, sorry, it was 5 p.m. 46. That was the end time. Maybe 5 PM 50 too. And it lasted about an hour and 30 an hour and 40 minutes. The strain shows how long it was."
    private let beforeThat = "no the end time was 17:50 and i started 1h and 40 minitus before that"

    /// What a message makes of a workout from 16:25 to 17:50.
    private func result(_ text: String, isFixing: Bool = true) -> String? {
        guard let fix = ActivityFix.read(text, isFixing: isFixing),
              let times = fix.times(from: at(16, 25), to: at(17, 50), now: now, calendar: calendar) else { return nil }
        return [times.start, times.end].map { Format.clock($0, timeZone: calendar.timeZone, uses24Hour: true) }.joined(separator: "-")
    }

    func testLongDictatedMessages() throws {
        let check = try XCTUnwrap(ActivityFix.read(earlierOrNot, isFixing: false))
        XCTAssertTrue(check.asksToCheck)
        XCTAssertEqual(check.focus, [.chest, .triceps, .core])

        XCTAssertEqual(result(aBitEarlier, isFixing: false), "16:10-17:50")
        XCTAssertEqual(result(misunderstood), "16:10-17:50")
        XCTAssertEqual(ActivityFix.read(misunderstood, isFixing: true)?.isCorrection, true)

        let no = try XCTUnwrap(ActivityFix.read(wayEarlier, isFixing: true))
        XCTAssertTrue(no.isCorrection && no.asksToCheck && !no.hasTimes)

        XCTAssertEqual(result(dictated), "16:16-17:46")
        XCTAssertEqual(result(beforeThat), "16:10-17:50")
    }

    func testOtherWaysToSayIt() {
        for (text, times) in [
            ("the workout started fifteen minutes earlier", "16:10-17:50"), ("mijn training begon een kwartier eerder", "16:10-17:50"),
            ("my workout started 10 minutes too late", "16:15-17:50"), ("my workout ended 10 minutes later", "16:25-18:00"),
            ("my workout ended 10 minutes too early", "16:25-18:00"), ("the session was 10 minutes longer", "16:25-18:00"),
            ("move the workout 10 minutes earlier", "16:15-17:40"), ("change the start of my workout from 16:25 to 16:02", "16:02-17:50"),
            ("the workout at 16:22 should start 15 minutes earlier", "16:10-17:50"), ("actually the session started at 4pm", "16:00-17:50"),
            ("make the gym session 90 minutes", "16:20-17:50")
        ] { XCTAssertEqual(result(text, isFixing: false), times, text) }
        XCTAssertEqual(ActivityFix.read("the workout at 17:35 should start 15 minutes earlier", isFixing: false)?.at, ClockTime(hour: 17, minute: 35, isExact: true))
    }

    func testAnswersRightAfterAChange() {
        for (text, times) in [
            ("no, the end was 10 minutes later", "16:25-18:00"), ("it was from 16:02 to 17:50", "16:02-17:50"),
            ("no, the workout was 1h40", "16:10-17:50"), ("it lasted 90 minutes", "16:20-17:50")
        ] {
            XCTAssertEqual(result(text), times, text)
        }
        XCTAssertNil(ActivityFix.read("it was from 16:02 to 17:50", isFixing: false), "Without a change before it, nobody knows what \"it\" is")
        XCTAssertNil(ActivityFix.read("that's wrong", isFixing: false))
        XCTAssertEqual(ActivityFix.read("that's wrong", isFixing: true)?.isCorrection, true)
    }

    func testLeavesEverythingElseAlone() {
        for text in ["I played tennis from 9 to 11", "I slept from 23:30 to 7:15", "I want to go to bed 30 minutes earlier", "undo", "thanks",
                     "my run was 5 minutes longer than last time", "set my alarm to 7:30", "the activity at 17:48 was tennis",
                     "how long did i sleep", "should I start my workout earlier?", "what can i do in 20 minutes", "give me a 30 minute workout",
                     "make me a 30 minute workout", "my dinner was at 7pm", "it hurts after 20 minutes", "rest 5 minutes longer?",
                     "my tennis session starts at 18:00", "no thanks", ""] {
            XCTAssertNil(ActivityFix.read(text, isFixing: false), text)
        }
        for text in ["I played tennis from 9 to 11", "I slept from 23:30 to 7:15", "set my alarm to 7:30", "what can i do in 20 minutes",
                     "give me a 30 minute workout", "my dinner was at 7pm", "it hurts after 20 minutes", "thanks", "no thanks"] {
            XCTAssertNil(ActivityFix.read(text, isFixing: true), text)
        }
    }

    func testTimesThatDontFitChangeNothing() {
        XCTAssertNil(result("the workout ended 3 hours later"), "That's in the future")
        XCTAssertNil(result("the workout started 82 minutes later"), "Hardly anything left")
    }

    func testYes() {
        for text in ["yes", "Yes please", "ok", "ja", "sure, do that"] { XCTAssertTrue(ActivityFix.isYes(text), text) }
        for text in ["no", "yes but 10 minutes earlier", "not yet", "do I need more sleep this week", ""] { XCTAssertFalse(ActivityFix.isYes(text), text) }
    }

    func testOnlyTimesYouSaid() {
        func said(_ hour: Int, _ minute: Int, _ text: String) -> Bool { ActivityDialog.said(ClockTime(hour: hour, minute: minute, isExact: true), in: text) }
        XCTAssertFalse(said(17, 35, aBitEarlier), "The AI worked that out itself, and wrong")
        XCTAssertFalse(said(18, 50, dictated))
        XCTAssertTrue(said(17, 46, dictated))
        XCTAssertTrue(said(17, 0, "around 5 pm"))
        XCTAssertTrue(said(17, 0, "5"))
        XCTAssertTrue(said(12, 0, "at noon"))
        XCTAssertTrue(said(17, 0, "from 5 for 2 hours"))
        XCTAssertFalse(said(14, 0, "for 2 hours"))
    }

    func testEarlierStartFromTheHeart() {
        let settings = ActivityDetector.Settings(restingHeartRate: 52, maxHeartRate: 196)
        let workout = ActivitySummary(id: "a", kind: .weightlifting, start: at(16, 25), end: at(17, 50), strain: 9, averageHeartRate: 120,
                                      maxHeartRate: 160, calories: 0, wasAutoDetected: true)
        func heart(upFrom start: Date) -> [MinuteHeartRate] {
            (0..<130).map { at(15, 42).addingTimeInterval(Double($0) * 60) }.map { MinuteHeartRate(time: $0, bpm: $0 >= start ? 110 : 62) }
        }
        XCTAssertEqual(ActivityDetector.earlierStart(of: workout, minutes: heart(upFrom: at(16, 10)), settings: settings), at(16, 10))
        XCTAssertNil(ActivityDetector.earlierStart(of: workout, minutes: heart(upFrom: at(16, 24)), settings: settings))
        XCTAssertNil(ActivityDetector.earlierStart(of: workout, minutes: [], settings: settings))
    }
}
