import XCTest

/// Opens the real app in the simulator, taps through it and saves screenshots.
final class UmbraUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITests"]
        app.launch()
        // Wait until the app has finished its launch animation and can be tapped.
        if !app.launchArguments.contains("-SplashTest") {
            let ready = NSPredicate(format: "hittable == true")
            let header = app.descendants(matching: .any)["dayTitleButton"].firstMatch
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: header)], timeout: 30)
        }
    }

    /// Waits until an element is gone.
    private func waitForGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testSplashPlaysThenShowsHome() {
        app.terminate()
        app.launchArguments = ["-UITests", "-SplashTest"]
        app.launch()
        XCTAssertTrue(element("splash").waitForExistence(timeout: 5), "Splash should show on launch")
        screenshot("00-splash")
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: element("splash"))
        waitForExpectations(timeout: 15)
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 5))
    }

    func testHomeShowsHeaderAndRings() {
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 10))
        XCTAssertTrue(element("profileButton").exists)
        XCTAssertTrue(element("bandButton").exists)
        XCTAssertTrue(element("ring-SLEEP").exists)
        XCTAssertTrue(element("ring-RECOVERY").exists)
        XCTAssertTrue(element("ring-STRAIN").exists)
        XCTAssertTrue(element("demoPill").exists)
        XCTAssertEqual(element("bandButton").label, "Band not connected", "No band in the simulator: red dot")
        XCTAssertTrue(element("tab-home").exists)
        XCTAssertTrue(element("tab-health").exists)
        XCTAssertTrue(element("tab-companion").exists)
        XCTAssertTrue(element("dayTitleButton").label.hasPrefix("TODAY"))
        screenshot("01-home-top")

        app.swipeUp()
        screenshot("02-home-middle")
        app.swipeUp()
        screenshot("03-home-bottom")
    }

    func testArrowsMoveBetweenDays() {
        let title = element("dayTitleButton")
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertFalse(element("nextDayButton").isEnabled, "Cannot go into the future")

        element("previousDayButton").tap()
        XCTAssertTrue(title.label.hasPrefix("YESTERDAY"))
        XCTAssertTrue(element("nextDayButton").isEnabled)
        screenshot("04-yesterday")

        element("nextDayButton").tap()
        XCTAssertTrue(title.label.hasPrefix("TODAY"))
    }

    func testCalendarOpensFromTheDate() {
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 10))
        element("dayTitleButton").tap()
        XCTAssertTrue(app.buttons["Go to today"].waitForExistence(timeout: 5))
        screenshot("05-calendar")
        app.buttons["Go to today"].tap()
        XCTAssertTrue(element("dayTitleButton").label.hasPrefix("TODAY"))
    }

    func testProfileOpens() {
        XCTAssertTrue(element("profileButton").waitForExistence(timeout: 10))
        element("profileButton").tap()
        XCTAssertTrue(element("closeProfile").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["PROFILE"].exists)
        sleep(1)
        screenshot("06-profile")

        // Tapping a value slides up a wheel picker.
        element("row-Height").tap()
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 5))
        wheel.adjust(toPickerWheelValue: "183 cm")
        screenshot("06b-profile-wheel")
        app.buttons["Done"].tap()
        XCTAssertTrue(element("row-Height").label.contains("183"))

        // The back arrow returns to the dashboard.
        element("closeProfile").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 5))
    }

    func testBandPageShowsStatusAndAdvanced() {
        XCTAssertTrue(element("bandButton").waitForExistence(timeout: 10))
        element("bandButton").tap()
        XCTAssertTrue(element("closeBand").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["DEVICE SETTINGS"].exists)
        XCTAssertTrue(element("bandHeader").exists)
        XCTAssertTrue(element("broadcastToggle").exists)
        XCTAssertFalse(app.buttons["Reconnect"].exists, "Status stays calm; tools live in Advanced")
        screenshot("07-band-status")

        element("bandInfoButton").tap()
        XCTAssertTrue(app.staticTexts["DEVICE & BATTERY"].waitForExistence(timeout: 5))
        screenshot("07c-band-info")
        element("closeInfo").tap()
        XCTAssertTrue(element("tab-Advanced").waitForExistence(timeout: 5))

        element("tab-Advanced").tap()
        XCTAssertTrue(element("row-Firmware").waitForExistence(timeout: 5))
        XCTAssertTrue(element("card-PAIR A BAND").exists)
        screenshot("07b-band-advanced")

        // Rename the band.
        element("bandName").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" One")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(element("bandName").label.uppercased().contains("ONE"), element("bandName").label)

        element("closeBand").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 5))
    }

    func testSyncBannerHiddenAtRest() {
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 10))
        let banner = element("syncBanner")
        let header = element("dayTitleButton")
        XCTAssertTrue(banner.exists)
        XCTAssertLessThan(banner.frame.maxY, header.frame.minY, "Banner waits above the header until you pull")
        XCTAssertLessThan(banner.frame.minY, 40, "Banner is tucked away at rest")
    }

    /// Shows the page as if pulled down (a test can't keep a finger down while it looks).
    func testPulledPageShowsSyncBanner() {
        app.terminate()
        app.launchArguments = ["-UITests", "-PulledBanner"]
        app.launch()
        let banner = element("syncBanner")
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(banner.frame.minY, 60, "Pulling down uncovers the banner")
        XCTAssertTrue(banner.label.contains("Not synced yet"), "No band in the simulator, so it is not synced")
        screenshot("01b-sync-banner")
    }

    func testSleepPlannerOpensFromSleepCard() {
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 10))
        let labelBefore = alarm.label
        alarm.tap()
        XCTAssertTrue(element("closePlanner").waitForExistence(timeout: 10), "Sleep planner should open")
        XCTAssertTrue(app.staticTexts["SLEEP PLANNER"].exists)
        XCTAssertTrue(element("plannedBedtime").exists)
        XCTAssertTrue(element("alarmToggle").exists)
        screenshot("08-sleep-planner")

        // The goal button steps through Peak → Perform → Get by and back.
        let goal = element("goalButton")
        let firstGoal = goal.label
        goal.tap()
        XCTAssertNotEqual(goal.label, firstGoal)
        goal.tap()
        goal.tap()
        XCTAssertEqual(goal.label, firstGoal)

        // The wake time card slides up a time wheel.
        element("wakeTimeCard").tap()
        XCTAssertTrue(element("wakeTimeDone").waitForExistence(timeout: 5))
        screenshot("08b-wake-time")
        element("wakeTimeDone").tap()

        element("closePlanner").tap()
        // Looking without changing keeps the same alarm.
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        XCTAssertEqual(alarm.label, labelBefore)
    }

    func testHealthTab() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 10))
        element("tab-health").tap()
        XCTAssertTrue(element("heartRateCard").waitForExistence(timeout: 5))
        XCTAssertTrue(element("healthMonitorCard").exists)
        XCTAssertTrue(element("stressMonitorCard").exists)
        sleep(1)
        screenshot("09-health")

        element("healthMonitorCard").tap()
        XCTAssertTrue(element("metric-RESP").waitForExistence(timeout: 5))
        XCTAssertTrue(element("metric-TEMP").exists)
        screenshot("09b-health-monitor")
        element("closeMonitor").tap()
        XCTAssertTrue(element("healthMonitorCard").waitForExistence(timeout: 5))

        element("tab-home").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 5))
    }

    func testCompanionSetsTheAlarm() {
        XCTAssertTrue(element("tab-companion").waitForExistence(timeout: 10))
        element("tab-companion").tap()
        XCTAssertTrue(element("companionInput").waitForExistence(timeout: 5))
        XCTAssertTrue(element("bubble-companion").exists, "Starts with a greeting")

        element("chip-Set my alarm to 7:30").tap()
        let done = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'alarm is set for'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))

        let input = element("companionInput")
        input.tap()
        input.typeText("How did I sleep?")
        element("companionSend").tap()
        let answer = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'You slept'")).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5))
        sleep(1)
        screenshot("10-companion")

        // The alarm really changed: the Home card shows it.
        element("tab-home").tap()
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        XCTAssertTrue(alarm.label.contains("7:30"), alarm.label)
    }

    func testAddEditAndDeleteAnActivity() {
        let add = element("addActivityButton")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(element("saveActivity").waitForExistence(timeout: 5))
        screenshot("11-add-activity")

        element("selectActivity").tap()
        XCTAssertTrue(element("kind-tennis").waitForExistence(timeout: 5))
        screenshot("11b-pick-activity")
        element("kind-tennis").tap()
        element("saveActivity").tap()

        let row = element("activity-tennis")
        XCTAssertTrue(row.waitForExistence(timeout: 5), "The new activity shows under My Day")
        screenshot("11c-my-day")

        row.tap()
        XCTAssertTrue(element("deleteActivity").waitForExistence(timeout: 5))
        element("deleteActivity").tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.tap()
        XCTAssertTrue(waitForGone(element("deleteActivity"), timeout: 15), "Editor closes")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForGone(element("activity-tennis"), timeout: 15), "Deleted")
    }

    func testCompanionLogsAnActivity() {
        XCTAssertTrue(element("tab-companion").waitForExistence(timeout: 10))
        element("tab-companion").tap()
        XCTAssertTrue(element("companionMic").waitForExistence(timeout: 5), "Microphone button when the field is empty")
        XCTAssertTrue(element("companionStatus").exists)
        element("chip-I slept from 23:30 to 7:15").tap()
        let added = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Added sleep'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        element("newChat").tap()
        XCTAssertTrue(waitForGone(added), "A new chat starts empty")
    }
}
