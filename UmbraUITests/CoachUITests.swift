import XCTest

/// Start-up, the Coach bubble and the chat.
final class CoachUITests: UmbraUITestCase {
    /// A first start: the splash plays and makes way for Home, and the Coach offers its model before any chat.
    func testSplashThenCoachOffersUmbraAI() {
        XCTAssertTrue(appears(element("splash")), "Splash should show on launch")
        screenshot("00-splash")
        XCTAssertTrue(waitForGone(element("splash")))
        XCTAssertTrue(appears(element("dayTitleButton")))

        open("coachBubble", expect: "downloadModel")
        XCTAssertFalse(element("companionInput").exists, "No chat until the model is there")
        screenshot("13-umbra-ai-offer")
    }

    /// What's in the text box and the last bubbles, for the message of a failure.
    private func chatNow() -> String {
        let bubbles = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'bubble-'")).allElementsBoundByIndex
        return "Box: \(element("companionInput").value ?? "nothing"). Chat: " + bubbles.suffix(3).map(\.label).joined(separator: " | ")
    }

    /// Opened from another tab: logs an activity, sets the alarm, remembers a fact, and the app really changed.
    func testCoachChangesTheApp() {
        open("tab-training", expect: "trainingHeadline")
        open("coachBubble", expect: "companionInput")
        XCTAssertTrue(element("bubble-companion").exists, "Starts with a greeting")
        XCTAssertTrue(element("companionMic").exists, "Microphone button when the field is empty")

        element("chip-I slept from 23:30 to 7:15").tap()
        XCTAssertTrue(appears(text(containing: "Added sleep")))
        element("chip-Set my alarm to 7:30").tap()
        XCTAssertTrue(appears(text(containing: "alarm is set for")))

        // Looking back: worked out by Umbra, also without the AI.
        let input = element("companionInput")
        input.tap()
        input.typeText("When was my recovery lowest?")
        element("companionSend").tap()
        XCTAssertTrue(appears(text(containing: "Lowest recovery")))

        input.tap()
        input.typeText("A long message that doesn't fit on one line, to see how the text box looks with a lot of words in it")
        screenshot("10-companion-long-text")
        XCTAssertTrue(appears(element("companionClear")), "A long text can be cleared. " + chatNow())
        element("companionClear").tap()
        XCTAssertTrue(waitForGone(element("companionClear")))
        XCTAssertTrue(appears(element("companionRestore")), "A cleared text can come back")

        input.tap()
        input.typeText("Remember that I play tennis on weekends")
        element("companionSend").tap()
        XCTAssertTrue(appears(text(containing: "Got it")), chatNow())
        XCTAssertTrue(holds("hittable == true", for: text(containing: "Got it")), "The chat scrolls to the newest answer")
        screenshot("10-companion")

        // The Coach switches something off and puts it back.
        for (order, answer) in [("Turn off Kitchen", "Kitchen is off now"), ("Undo", "back to how it was")] {
            input.tap()
            input.typeText(order)
            // A slow Mac may still be typing: sending now would send half a word.
            XCTAssertTrue(holds("value == '\(order)'", for: input, timeout: 60), "Typed. " + chatNow())
            element("companionSend").tap()
            XCTAssertTrue(appears(text(containing: answer), timeout: 45), order + ". " + chatNow())
        }

        XCTAssertTrue(closeCoach())
        XCTAssertTrue(element("trainingHeadline").exists, "Back on the same tab")
        element("tab-home").tap()
        let alarm = element("alarmButton")
        XCTAssertTrue(appears(alarm))
        XCTAssertTrue(alarm.label.contains("7:30"), alarm.label)

        open("profileButton", expect: "closeProfile")
        tapScrolling("settingsCoach", expect: "memoryRow")
        tapScrolling("memoryRow", expect: "memoryToggle")
        XCTAssertTrue(appears(text(containing: "I play tennis on weekends")), "The fact shows in What Umbra knows")
    }
}
