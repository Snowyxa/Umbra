import XCTest

/// Opens the real app in the simulator, taps through it and saves screenshots.
final class UmbraUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITests"]
        app.launch()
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
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 5))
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
        app.navigationBars["Profile"].buttons.firstMatch.tap()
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
        XCTAssertTrue(app.staticTexts["Device & battery"].waitForExistence(timeout: 5))
        screenshot("07c-band-info")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(element("tab-Advanced").waitForExistence(timeout: 5))

        element("tab-Advanced").tap()
        XCTAssertTrue(element("row-Firmware").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Reconnect"].exists)
        screenshot("07b-band-advanced")

        // Rename the band.
        element("bandName").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(" One")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(element("bandName").label.uppercased().contains("ONE"))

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

    func testAlarmSheetOpensFromSleepCard() {
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 10))
        let labelBefore = alarm.label
        XCTAssertTrue(alarm.isHittable, "Alarm button should be on screen")
        alarm.tap()
        let opened = app.navigationBars["Alarm"].waitForExistence(timeout: 10)
        screenshot("08-alarm")
        XCTAssertTrue(opened, "Alarm sheet should open")
        app.buttons["Save"].tap()
        // Saving without changes must keep the same alarm time.
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        XCTAssertEqual(alarm.label, labelBefore)
    }
}
