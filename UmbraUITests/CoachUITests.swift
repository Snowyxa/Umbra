import XCTest

/// The Coach bubble and chat.
final class CoachUITests: UmbraUITestCase {
    func testCoachNeedsUmbraAI() {
        open("coachBubble", expect: "downloadModel")
        XCTAssertFalse(element("companionInput").exists, "No chat until the model is there")
        screenshot("13-umbra-ai-offer")
    }

    /// Opened from another tab: logs an activity, sets the alarm, remembers a fact, and the app really changed.
    func testCoachChangesTheApp() {
        open("tab-training", expect: "trainingHeadline")
        open("coachBubble", expect: "companionInput")
        XCTAssertTrue(element("bubble-companion").exists, "Starts with a greeting")
        XCTAssertTrue(element("companionMic").exists, "Microphone button when the field is empty")

        element("chip-I slept from 23:30 to 7:15").tap()
        XCTAssertTrue(text(containing: "Added sleep").waitForExistence(timeout: 15))
        element("chip-Set my alarm to 7:30").tap()
        XCTAssertTrue(text(containing: "alarm is set for").waitForExistence(timeout: 15))

        let input = element("companionInput")
        input.tap()
        input.typeText("Remember that I play tennis on weekends")
        element("companionSend").tap()
        XCTAssertTrue(text(containing: "Got it").waitForExistence(timeout: 15))
        screenshot("10-companion")

        XCTAssertTrue(closeCoach())
        XCTAssertTrue(element("trainingHeadline").exists, "Back on the same tab")
        element("tab-home").tap()
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 15))
        XCTAssertTrue(alarm.label.contains("7:30"), alarm.label)

        open("profileButton", expect: "closeProfile")
        tapScrolling("settingsCoach")
        XCTAssertTrue(element("memoryRow").waitForExistence(timeout: 15))
        tapScrolling("memoryRow")
        XCTAssertTrue(text(containing: "I play tennis on weekends").waitForExistence(timeout: 15), "The fact shows in What Umbra knows")
    }
}
