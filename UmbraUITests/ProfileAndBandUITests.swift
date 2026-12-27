import XCTest

/// Profile and settings, the band page, and adding, editing and deleting an activity.
final class ProfileAndBandUITests: UmbraUITestCase {
    func testProfileAndSettings() {
        open("profileButton", expect: "closeProfile")
        screenshot("06-profile")

        // A value opens its wheel. One notch only: the test runner turns a wheel step by step, and turning
        // the 570-step body-fat wheel is what made this test run out of time.
        tapScrolling("profileBody", expect: "bodyNumbers")
        tapScrolling("bodyNumbers")
        tapScrolling("row-Height")
        let wheel = app.pickerWheels.firstMatch
        XCTAssertTrue(appears(wheel))
        let start = Int((wheel.value as? String ?? "").prefix(while: \.isNumber)) ?? 180
        wheel.adjust(toPickerWheelValue: "\(start + 1) cm")
        app.buttons["Done"].tap()
        XCTAssertTrue(waitForGone(wheel))
        XCTAssertTrue(element("row-Height").label.contains("\(start + 1)"), element("row-Height").label)
        XCTAssertTrue(element("restingBurn").exists)
        close("closeBody")

        tapScrolling("settingsData")
        tapScrolling("loadRow")
        XCTAssertTrue(appears(text(containing: "Working in the background")))
        screenshot("20b-battery-and-phone")
        app.buttons.matching(identifier: "closeSettingsPage").allElementsBoundByIndex.last?.tap()
        XCTAssertTrue(appears(element("loadRow")))
        close("closeSettingsPage")

        tapScrolling("settingsNotifications")
        XCTAssertTrue(appears(element("notice-umbraClosed")))
        screenshot("20-notifications")
        close("closeSettingsPage")

        // Your own theme: starts as a copy, goes on when you save it. (Colours are tested in UmbraKit.)
        tapScrolling("settingsAppearance")
        open("theme-new", expect: "saveTheme")
        screenshot("26-theme-maker")
        close("saveTheme")
        XCTAssertTrue(appears(element("editTheme")), "The new theme is on now")
        // Then a light one: that is the furthest from the original.
        element("theme-pearl").tap()
        XCTAssertTrue(element("theme-pearl").isSelected)
        screenshot("22-theme-pearl")
        // How see-through the bar is; the bar is on this page, so you see it change.
        for look in ["solid", "clear"] {
            tapScrolling("barGlass-\(look)")
            XCTAssertTrue(element("barGlass-\(look)").isSelected, look)
            screenshot("22c-bar-\(look)")
        }
        // The bar slides away on the way down and comes back on the way up.
        tapScrolling("barHidesToggle")
        let hides = element("barHidesToggle")
        if !holds("value == '1'", for: hides, timeout: 3) { hides.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap() }
        XCTAssertTrue(holds("value == '1'", for: hides, timeout: 3))
        let from = hides.frame.minY
        app.swipeUp()
        // It slides below the edge of the screen. iOS 26 still lists it there, so look at where it is, not whether it exists.
        let bar = element("tab-home"), bottom = app.windows.firstMatch.frame.maxY
        func isOnScreen(_ wanted: Bool) -> Bool {
            for _ in 0..<8 where (bar.exists && bar.frame.minY < bottom) != wanted { RunLoop.current.run(until: Date().addingTimeInterval(0.3)) }
            return (bar.exists && bar.frame.minY < bottom) == wanted
        }
        XCTAssertTrue(isOnScreen(false), "Scrolling down hides the bar. The page went from \(from) to \(hides.exists ? "\(hides.frame.minY)" : "out of sight")")
        app.swipeDown()
        XCTAssertTrue(isOnScreen(true), "Scrolling up brings it back")
        tapScrolling("backdrop-scene:night")
        XCTAssertTrue(element("backdrop-scene:night").isSelected)
        screenshot("22b-coach-backdrop")
        tapScrolling("barHidesToggle")
        if !holds("value == '0'", for: hides, timeout: 3) { hides.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap() }
        // Another animal for the Coach; it shows in the tab bar too (see 23-pearl-health).
        tapScrolling("animal-panda")
        XCTAssertTrue(element("animal-panda").isSelected, "The panda is picked")
        screenshot("22b-coach-animals")
        // Another design around Umbra Age (see 23-pearl-health).
        tapScrolling("vortexPicker")
        let orbits = app.buttons["Orbits"]
        XCTAssertTrue(appears(orbits))
        orbits.tap()
        XCTAssertTrue(appears(text(containing: "Orbits")), "The new design is picked")
        close("closeSettingsPage")

        // Switching Kitchen off takes its tab away.
        tapScrolling("settingsKitchen")
        let toggle = element("kitchenToggle")
        XCTAssertTrue(appears(toggle))
        XCTAssertTrue(element("tab-kitchen").exists)
        // The switch knob itself (a plain tap on the row's middle can miss it).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertTrue(waitForGone(element("tab-kitchen")), "No Kitchen tab when it's off")
        close("closeSettingsPage")
        close("closeProfile")
        open("tab-health", expect: "umbraAge")
        screenshot("23-pearl-health")
    }

    func testBandPage() {
        open("bandButton", expect: "bandHeader")
        XCTAssertTrue(element("broadcastToggle").exists)
        XCTAssertTrue(text(containing: "Never").exists, "Never synced in the simulator")
        screenshot("07-band-status")

        // Off for a new user, and switching it on warns about the battery first.
        let broadcast = app.switches["broadcastToggle"]
        XCTAssertEqual(broadcast.value as? String, "0", "Broadcast is off by default")
        broadcast.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        let cancel = app.alerts.buttons["Cancel"]
        XCTAssertTrue(appears(cancel))
        screenshot("07-band-broadcast")
        cancel.tap()
        XCTAssertTrue(waitForGone(cancel))
        XCTAssertEqual(broadcast.value as? String, "0", "Cancel leaves it off")

        open("bandInfoButton", expect: "closeInfo")
        close("closeInfo")

        // Rename the band.
        element("bandName").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(appears(field))
        field.tap()
        field.typeText(" One")
        app.alerts.buttons["Save"].tap()
        XCTAssertTrue(holds("label CONTAINS[c] 'one'", for: element("bandName")), element("bandName").label)

        open("bandAdvanced", expect: "row-Firmware")
        XCTAssertTrue(element("card-PAIR A BAND").exists)

        let strong = element("alarmStrength-strong")
        swipeUp(to: strong)
        strong.tap()
        XCTAssertTrue(strong.isSelected, "Strong is picked")
        XCTAssertFalse(element("testAlarm").isEnabled, "No band in the simulator, so nothing to test")
        screenshot("07d-alarm-vibration")
        open("back", expect: "closeBand")
        close("closeBand")
    }

    func testAddEditAndDeleteAnActivity() {
        XCTAssertTrue(appears(element("addActivityButton")))
        // Demo days can already have tennis today, so count the tennis rows first.
        let rows = app.descendants(matching: .any).matching(identifier: "activity-tennis")
        let before = rows.count
        tapScrolling("addActivityButton")
        open("selectActivity", expect: "kind-tennis")
        element("kind-tennis").tap()
        element("saveActivity").tap()

        // The new row is the one that isn't a demo ("AUTO") entry.
        let row = rows.matching(NSPredicate(format: "NOT (label CONTAINS 'AUTO')")).firstMatch
        XCTAssertTrue(appears(row), "The new activity shows under My Day")
        screenshot("11c-my-day")

        row.tap()
        XCTAssertTrue(appears(element("deleteActivity")))
        element("deleteActivity").tap()
        let confirm = app.buttons["Delete"].firstMatch
        XCTAssertTrue(appears(confirm))
        confirm.tap()
        XCTAssertTrue(waitForGone(element("deleteActivity")), "Editor closes")
        XCTAssertTrue(holds("count == \(before)", for: rows), "Deleted")
    }

    /// A new person's first screen: Start stays off until everything is answered, then Umbra opens.
    func testSetupAsksThenOpensUmbra() {
        let start = element("setupStart")
        XCTAssertTrue(appears(start), "setup screen")
        XCTAssertFalse(start.isEnabled, "nothing is filled in beforehand")
        screenshot("27-setup")
        for row in ["Born in", "Sex", "Height", "Weight"] {
            open("row-\(row)", expect: "wheelSheet")
            app.buttons["Done"].firstMatch.tap()
            XCTAssertTrue(waitForGone(element("wheelSheet")), "\(row) picked")
        }
        screenshot("27b-setup-done")
        open("setupStart", expect: "dayTitleButton")

        // The morning check-in, then what Umbra learned.
        tapScrolling("feeling-Great")
        // The habits below the screen only exist once you scroll to them, and how far that is depends on the
        // text above them, which changes during the day.
        for _ in 0..<3 where !element("habit-none").exists { app.swipeUp() }
        tapScrolling("habit-none", expect: "checkInDone")
        screenshot("27c-check-in")
        tapScrolling("checkInDone")
        XCTAssertTrue(waitForGone(element("checkInDone")), "check-in is gone after Done")
        app.swipeDown()
        app.swipeDown()
        open("profileButton", expect: "closeProfile")
        tapScrolling("learnedRow", expect: "checkInToggle")
        screenshot("27d-learned")
    }
}
