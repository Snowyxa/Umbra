import XCTest
@testable import UmbraKit

final class AlarmOrderTests: XCTestCase {
    func testTimes() {
        let said: [(String, Int, Int)] = [
            ("wake me up at quarter past six", 6, 15), ("Set the alarm for 7", 7, 0), ("Can you wake me at 5:50?", 5, 50),
            ("alarm at 7.30", 7, 30), ("Set an alarm for half past seven", 7, 30), ("wake me at six in the evening", 18, 0),
            ("wake me up at 6 pm", 18, 0), ("Move my alarm to 8 am", 8, 0), ("I have to be up at quarter to 7", 6, 45),
            ("I need to wake up at 6 tomorrow", 6, 0), ("Set my alarm for 6 30", 6, 30), ("set the alarm to 10", 10, 0),
            ("I want to wake up at 12", 12, 0), ("Get me up at ten to seven", 6, 50), ("wake me at 5 to 7", 6, 55), ("I want to sleep in, set it to 9:30 tomorrow, the alarm", 9, 30)
        ]
        for (text, hour, minute) in said { XCTAssertEqual(AlarmOrder.read(text), .set(hour: hour, minute: minute), text) }
    }

    func testOnOffAndShifts() {
        for text in ["no alarm tomorrow please", "turn off my alarm", "don't wake me tomorrow", "cancel the alarm", "Turn the alarm off for the weekend"] {
            XCTAssertEqual(AlarmOrder.read(text), .off, text)
        }
        XCTAssertEqual(AlarmOrder.read("turn my alarm back on"), .on)
        XCTAssertEqual(AlarmOrder.read("set my alarm half an hour earlier"), .shift(-30))
        XCTAssertEqual(AlarmOrder.read("wake me up 15 minutes later"), .shift(15))
    }

    /// Questions, things that happened, and messages with a second order stay with the AI.
    func testLeavesTheRestAlone() {
        for text in ["What time is my alarm?", "My alarm went off at 6:30", "I woke up at 7", "Don't turn off the alarm", "make the alarm stronger",
                     "is my alarm on?", "When should I wake up tomorrow?", "wake me up in 8 hours", "I feel tired when I wake up",
                     "Wake me at 7 and put rest on friday", "Why did my alarm not go off?", "I want to wake up feeling better",
                     "The alarm is annoying", "my alarm was at 7 today", "Set my alarm to 6:45 and make it buzz stronger", "How did I sleep?"] {
            XCTAssertNil(AlarmOrder.read(text), text)
        }
    }

    func testChecksTheAI() {
        XCTAssertEqual(AlarmOrder.checked(hour: 18, minute: 15, said: "wake me up at quarter past six and turn on broadcast")?.hour, 6)
        XCTAssertEqual(AlarmOrder.checked(hour: 6, minute: 45, said: "Set my alarm to 6:45 and make it buzz stronger")?.minute, 45)
        XCTAssertEqual(AlarmOrder.checked(hour: 8, minute: 0, said: "move my alarm from 7 to 8")?.hour, 8)
        XCTAssertNil(AlarmOrder.checked(hour: 7, minute: 0, said: "wake me early"))
        XCTAssertNil(AlarmOrder.checked(hour: 7, minute: 0, said: "wake me 8 hours after 23:00"))
    }

    func testSleepGoalInYourOwnWords() {
        XCTAssertEqual(SleepGoal.said(in: "Tomorrow is important, I want the best possible sleep goal"), .peak)
        XCTAssertEqual(SleepGoal.said(in: "only the bare minimum of sleep tonight"), .getBy)
        XCTAssertEqual(SleepGoal.said(in: "set my sleep goal to normal"), .perform)
        XCTAssertNil(SleepGoal.said(in: "change my sleep goal"))
        XCTAssertNil(SleepGoal.said(in: "is peak better than perform?"))
    }

    func testReadsToolsFromText() {
        let text = "Sure.\n<function name=\"setAlarm\"><param name=\"hour\">6</param><param name=\"minute\">45</param></function>\n<function name=\"undo\"></function>"
        XCTAssertEqual(CoachToolText.calls(in: text), [.init(name: "setAlarm", values: ["hour": "6", "minute": "45"]), .init(name: "undo", values: [:])])
        XCTAssertEqual(CoachToolText.visible(text), "Sure.")
        XCTAssertEqual(CoachToolText.calls(in: "<function name=\"rememberFact\"><param name=\"fact\"><![CDATA[Runs < 5 km]]></param></function>").first?.values["fact"], "Runs < 5 km")
        // Still being written: nothing to see and nothing to do yet.
        XCTAssertEqual(CoachToolText.visible("Okay. <function name=\"setAl"), "Okay.")
        XCTAssertTrue(CoachToolText.calls(in: "<function name=\"undo\">").isEmpty)
    }
}
