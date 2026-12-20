import XCTest

/// The Coach bubble and chat.
final class CoachUITests: UmbraUITestCase {
    func testCoachBubbleOpensOnEveryTab() {
        XCTAssertTrue(element("tab-training").waitForExistence(timeout: 20))
        element("tab-training").tap()
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 15))
        element("coachBubble").tap()
        XCTAssertTrue(element("closeCoach").waitForExistence(timeout: 15))
        screenshot("17-coach-sheet")
        XCTAssertTrue(closeCoach())
        XCTAssertTrue(element("trainingHeadline").exists, "Back on the same tab")
    }

    func testCoachNeedsUmbraAI() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 30))
        element("coachBubble").tap()
        XCTAssertTrue(element("downloadModel").waitForExistence(timeout: 20), "The Coach asks to download the model first")
        XCTAssertFalse(element("companionInput").exists, "No chat until the model is there")
        sleep(1)
        screenshot("13-umbra-ai-offer")
    }

    func testCompanionLogsAnActivity() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 20))
        element("coachBubble").tap()
        XCTAssertTrue(element("companionMic").waitForExistence(timeout: 15), "Microphone button when the field is empty")
        XCTAssertTrue(element("companionStatus").exists)
        element("chip-I slept from 23:30 to 7:15").tap()
        let added = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Added sleep'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 15))
        element("newChat").tap()
        XCTAssertTrue(waitForGone(added), "A new chat starts empty")
    }

    func testCompanionRemembersAndMemoryPageShowsIt() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 20))
        element("coachBubble").tap()
        let input = element("companionInput")
        XCTAssertTrue(input.waitForExistence(timeout: 15))
        input.tap()
        input.typeText("Remember that I play tennis on weekends")
        element("companionSend").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Got it'")).firstMatch.waitForExistence(timeout: 15))

        XCTAssertTrue(closeCoach())
        element("tab-home").tap()
        element("profileButton").tap()
        let coachPage = element("settingsCoach")
        XCTAssertTrue(coachPage.waitForExistence(timeout: 15))
        for _ in 0..<6 where !coachPage.isHittable { app.swipeUp() }
        coachPage.tap()
        let row = element("memoryRow")
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        let fact = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'I play tennis on weekends'")).firstMatch
        XCTAssertTrue(fact.waitForExistence(timeout: 15), "The fact shows in What Umbra knows")
        sleep(1)
        screenshot("15-memory")
    }

    func testCompanionSetsTheAlarm() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 20))
        element("coachBubble").tap()
        XCTAssertTrue(element("companionInput").waitForExistence(timeout: 15))
        XCTAssertTrue(element("bubble-companion").exists, "Starts with a greeting")

        element("chip-Set my alarm to 7:30").tap()
        let done = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'alarm is set for'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15))

        let input = element("companionInput")
        input.tap()
        input.typeText("How did I sleep?")
        element("companionSend").tap()
        let answer = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'You slept'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 15))
        sleep(1)
        screenshot("10-companion")

        // The alarm really changed: the Home card shows it.
        XCTAssertTrue(closeCoach())
        element("tab-home").tap()
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 15))
        XCTAssertTrue(alarm.label.contains("7:30"), alarm.label)
    }
}
