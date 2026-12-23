import XCTest

/// Profile and settings, the band page, and adding, editing and deleting an activity.
final class ProfileAndBandUITests: UmbraUITestCase {
    func testProfileAndSettings() {
        open("profileButton", expect: "closeProfile")
        screenshot("06-profile")

        // A value opens its wheel. One notch only: the test runner turns a wheel step by step, and turning
        // the 570-step body-fat wheel is what made this test run out of time.
        tapScrolling("row-Height")
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 15))
        let start = Int((wheel.value as? String ?? "").prefix(while: \.isNumber)) ?? 180
        wheel.adjust(toPickerWheelValue: "\(start + 1) cm")
        app.buttons["Done"].tap()
        XCTAssertTrue(waitForGone(wheel))
        XCTAssertTrue(element("row-Height").label.contains("\(start + 1)"), element("row-Height").label)
        XCTAssertTrue(element("restingBurn").exists)

        tapScrolling("settingsNotifications")
        XCTAssertTrue(element("notice-umbraClosed").waitForExistence(timeout: 15))
        screenshot("20-notifications")
        close("closeSettingsPage")

        // Another theme, light on purpose: that one is the furthest from the original.
        tapScrolling("settingsAppearance")
        XCTAssertTrue(element("theme-pearl").waitForExistence(timeout: 15))
        element("theme-sakura").tap()
        screenshot("21-theme-sakura")
        element("theme-pearl").tap()
        XCTAssertTrue(element("theme-pearl").isSelected)
        screenshot("22-theme-pearl")

        // Your own theme: starts as a copy, goes on when you save it.
        open("theme-new", expect: "saveTheme")
        screenshot("26-theme-maker")
        close("saveTheme")
        XCTAssertFalse(element("theme-pearl").isSelected, "The new theme is on now")
        open("editTheme", expect: "saveTheme")
        close("closeThemeMaker")
        element("theme-pearl").tap()
        close("closeSettingsPage")

        // Switching Kitchen off takes its tab away.
        tapScrolling("settingsKitchen")
        let toggle = element("kitchenToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        XCTAssertTrue(element("tab-kitchen").exists)
        // The switch knob itself (a plain tap on the row's middle can miss it).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertTrue(waitForGone(element("tab-kitchen")), "No Kitchen tab when it's off")
        close("closeSettingsPage")
        close("closeProfile")
        open("tab-health", expect: "heartRateCard")
        XCTAssertFalse(element("mealsCard").exists, "No meals in Health when it's off")
        // The other pages in the light theme, to look at.
        screenshot("23-pearl-health")
        element("tab-training").tap()
        screenshot("24-pearl-training")
        open("tab-home", expect: "dayTitleButton")
        screenshot("25-pearl-home")
    }

    func testBandPage() {
        open("bandButton", expect: "bandHeader")
        XCTAssertTrue(element("broadcastToggle").exists)
        XCTAssertTrue(text(containing: "Never").exists, "Never synced in the simulator")
        screenshot("07-band-status")

        open("bandInfoButton", expect: "closeInfo")
        close("closeInfo")

        open("tab-Advanced", expect: "row-Firmware")
        XCTAssertTrue(element("card-PAIR A BAND").exists)

        // Rename the band.
        element("bandName").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText(" One")
        app.alerts.buttons["Save"].tap()
        let renamed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] 'one'"), object: element("bandName"))
        XCTAssertEqual(XCTWaiter.wait(for: [renamed], timeout: 15), .completed, element("bandName").label)

        let strong = element("alarmStrength-strong")
        for _ in 0..<4 where !strong.isHittable { app.swipeUp() }
        strong.tap()
        XCTAssertTrue(strong.isSelected, "Strong is picked")
        XCTAssertFalse(element("testAlarm").isEnabled, "No band in the simulator, so nothing to test")
        screenshot("07d-alarm-vibration")
        close("closeBand")
    }

    func testAddEditAndDeleteAnActivity() {
        let add = element("addActivityButton")
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        // Demo days can already have tennis today, so count the tennis rows first.
        let rows = app.descendants(matching: .any).matching(identifier: "activity-tennis")
        let before = rows.count
        tapScrolling("addActivityButton")
        open("selectActivity", expect: "kind-tennis")
        element("kind-tennis").tap()
        element("saveActivity").tap()

        // The new row is the one that isn't a demo ("AUTO") entry.
        let row = rows.matching(NSPredicate(format: "NOT (label CONTAINS 'AUTO')")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "The new activity shows under My Day")
        screenshot("11c-my-day")

        row.tap()
        XCTAssertTrue(element("deleteActivity").waitForExistence(timeout: 15))
        element("deleteActivity").tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        confirm.tap()
        XCTAssertTrue(waitForGone(element("deleteActivity")), "Editor closes")
        let deleted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before), object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [deleted], timeout: 15), .completed, "Deleted")
    }
}
