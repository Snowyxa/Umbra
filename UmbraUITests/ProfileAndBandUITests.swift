import XCTest

/// Profile, band page and adding, editing and deleting activities.
final class ProfileAndBandUITests: UmbraUITestCase {
    func testProfileOpens() {
        XCTAssertTrue(element("profileButton").waitForExistence(timeout: 20))
        element("profileButton").tap()
        XCTAssertTrue(element("closeProfile").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["PROFILE"].exists)
        sleep(1)
        screenshot("06-profile")

        // Tapping a value slides up a wheel picker.
        tapScrolling("row-Height")
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(wheel.waitForExistence(timeout: 15))
        wheel.adjust(toPickerWheelValue: "183 cm")
        screenshot("06b-profile-wheel")
        app.buttons["Done"].tap()
        XCTAssertTrue(element("row-Height").label.contains("183"))

        // Body fat from the gym scale makes the resting burn use fat-free mass.
        let before = element("restingBurn").label
        tapScrolling("row-Body fat")
        let fatWheel = app.pickerWheels.firstMatch
        XCTAssertTrue(fatWheel.waitForExistence(timeout: 15))
        fatWheel.adjust(toPickerWheelValue: "12.0 %")
        app.buttons["Done"].tap()
        XCTAssertTrue(element("row-Body fat").label.contains("12.0"))
        XCTAssertNotEqual(element("restingBurn").label, before, "Resting burn changes with body fat")
        screenshot("06c-profile-body")

        // The back arrow returns to the dashboard.
        element("closeProfile").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 15))
    }

    func testBandPageShowsStatusAndAdvanced() {
        XCTAssertTrue(element("bandButton").waitForExistence(timeout: 20))
        element("bandButton").tap()
        XCTAssertTrue(element("closeBand").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["DEVICE SETTINGS"].exists)
        XCTAssertTrue(element("bandHeader").exists)
        XCTAssertTrue(element("broadcastToggle").exists)
        XCTAssertFalse(app.buttons["Reconnect"].exists, "Status stays calm; tools live in Advanced")
        screenshot("07-band-status")

        element("bandInfoButton").tap()
        XCTAssertTrue(app.staticTexts["DEVICE & BATTERY"].waitForExistence(timeout: 15))
        screenshot("07c-band-info")
        element("closeInfo").tap()
        XCTAssertTrue(element("tab-Advanced").waitForExistence(timeout: 15))

        element("tab-Advanced").tap()
        XCTAssertTrue(element("row-Firmware").waitForExistence(timeout: 15))
        XCTAssertTrue(element("card-PAIR A BAND").exists)
        screenshot("07b-band-advanced")
        let strong = element("alarmStrength-strong")
        for _ in 0..<4 where !strong.isHittable { app.swipeUp() }
        strong.tap()
        XCTAssertTrue(strong.isSelected, "Strong is picked")
        XCTAssertFalse(element("testAlarm").isEnabled, "No band in the simulator, so nothing to test")
        sleep(1)
        screenshot("07d-alarm-vibration")
        for _ in 0..<4 where !element("card-PAIR A BAND").isHittable { app.swipeDown() }

        // Rename the band.
        element("bandName").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15))
        field.tap()
        field.typeText(" One")
        app.alerts.buttons["Save"].tap()
        let renamed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] 'one'"), object: element("bandName"))
        XCTAssertEqual(XCTWaiter.wait(for: [renamed], timeout: 15), .completed, element("bandName").label)

        element("closeBand").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 15))
    }

    func testAddEditAndDeleteAnActivity() {
        let add = element("addActivityButton")
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        sleep(1)
        // Demo days can already have tennis today, so count the tennis rows while Home is on screen.
        let tennisRows = app.descendants(matching: .any).matching(identifier: "activity-tennis")
        let before = tennisRows.count
        add.tap()
        XCTAssertTrue(element("saveActivity").waitForExistence(timeout: 15))
        screenshot("11-add-activity")

        element("selectActivity").tap()
        XCTAssertTrue(element("kind-tennis").waitForExistence(timeout: 15))
        screenshot("11b-pick-activity")
        element("kind-tennis").tap()
        element("saveActivity").tap()

        // The new row is the one that isn't a demo ("AUTO") entry.
        let row = tennisRows.matching(NSPredicate(format: "NOT (label CONTAINS 'AUTO')")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "The new activity shows under My Day")
        screenshot("11c-my-day")

        row.tap()
        XCTAssertTrue(element("deleteActivity").waitForExistence(timeout: 15))
        element("deleteActivity").tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 20))
        confirm.tap()
        XCTAssertTrue(waitForGone(element("deleteActivity"), timeout: 15), "Editor closes")
        XCTAssertTrue(add.waitForExistence(timeout: 20))
        let deleted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before), object: tennisRows)
        XCTAssertEqual(XCTWaiter.wait(for: [deleted], timeout: 15), .completed, "Deleted")
    }
}
