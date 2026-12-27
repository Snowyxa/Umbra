import XCTest

/// Home: days, calendar, dashboard and the sleep planner.
final class HomeUITests: UmbraUITestCase {
    func testHomeDaysPlannerAndDashboard() throws {
        let onScreen = try identifiersOnScreen()
        for id in ["profileButton", "ring-SLEEP", "ring-RECOVERY", "ring-STRAIN", "stressMonitorTile", "healthMonitorTile", "demoPill"] {
            XCTAssertTrue(onScreen.contains(id), id)
        }
        XCTAssertEqual(element("bandButton").label, "Band not connected", "No band in the simulator: red dot")
        XCTAssertLessThan(element("syncBanner").frame.maxY, element("ring-SLEEP").frame.minY, "The sync box waits above the page")
        screenshot("01-home-top")

        // The arrows move between days, never into the future.
        let title = element("dayTitleButton")
        XCTAssertTrue(title.label.hasPrefix("TODAY"))
        XCTAssertFalse(element("nextDayButton").isEnabled)
        element("previousDayButton").tap()
        XCTAssertTrue(title.label.hasPrefix("YESTERDAY"))

        // The calendar brings you back.
        title.tap()
        let today = app.buttons["Go to today"]
        XCTAssertTrue(appears(today))
        screenshot("05-calendar")
        today.tap()
        XCTAssertTrue(waitForGone(today))
        XCTAssertTrue(title.label.hasPrefix("TODAY"))

        checkSleepPlanner()

        // A dashboard line opens its week.
        tapScrolling("dashboard-restingHeartRate")
        XCTAssertTrue(appears(element("metricBars")))
        XCTAssertTrue(text(containing: "30-DAY AVERAGE").exists)
        screenshot("18-metric-week")
        close("closeMetric")
        screenshot("03-home-dashboard")

        // A new line goes on the dashboard, and times of day have their own chart.
        tapScrolling("customizeDashboard", expect: "saveDashboard")
        // The list only makes the rows you can see.
        let add = element("add-bedtime")
        for _ in 0..<6 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        close("saveDashboard")
        // It's the last line of the page, so it can't come as high as `tapScrolling` wants. Its top half is clear of the bar.
        let bedtime = element("dashboard-bedtime")
        XCTAssertTrue(appears(bedtime))
        for _ in 0..<4 { app.swipeUp() }
        XCTAssertLessThan(bedtime.frame.midY, app.windows.firstMatch.frame.maxY - 130, "The last line stays above the tab bar")
        bedtime.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()
        XCTAssertTrue(appears(element("metricBars")))
        screenshot("18b-metric-bedtime")
        close("closeMetric")
    }

    private func checkSleepPlanner() {
        let alarm = element("alarmButton")
        XCTAssertTrue(appears(alarm))
        let before = alarm.label
        open("alarmButton", expect: "closePlanner")
        XCTAssertTrue(element("plannedBedtime").exists)
        XCTAssertTrue(element("alarmToggle").exists)
        screenshot("08-sleep-planner")

        // One tap picks a goal. (The meter's number isn't checked: late at night it counts what's left of the night.)
        XCTAssertTrue(element("sleepMeter").exists)
        for goal in ["getBy", "peak", "perform"] {
            tapScrolling("goal-\(goal)")
            XCTAssertTrue(element("goal-\(goal)").isSelected, goal)
            screenshot("08-sleep-planner-\(goal)")
        }

        open("wakeTimeCard", expect: "wakeTimeDone")
        element("wakeTimeDone").tap()
        close("closePlanner")
        XCTAssertEqual(alarm.label, before, "Looking without changing keeps the alarm")
    }
}
