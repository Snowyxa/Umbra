import XCTest

/// Home: header, rings, days, calendar, sync banner, splash, sleep planner, brief and detail pages.
final class HomeUITests: UmbraUITestCase {
    func testSplashPlaysThenShowsHome() {
        XCTAssertTrue(element("splash").waitForExistence(timeout: 15), "Splash should show on launch")
        screenshot("00-splash")
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: element("splash"))
        waitForExpectations(timeout: 15)
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 15))
    }

    func testHomeHeaderRingsDaysAndCalendar() {
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 20))
        XCTAssertTrue(element("profileButton").exists)
        XCTAssertTrue(element("bandButton").exists)
        XCTAssertTrue(element("ring-SLEEP").exists)
        XCTAssertTrue(element("ring-RECOVERY").exists)
        XCTAssertTrue(element("ring-STRAIN").exists)
        XCTAssertTrue(element("stressMonitorTile").exists, "Stress Monitor under the rings")
        XCTAssertTrue(element("healthMonitorTile").exists, "Health Monitor under the rings")
        XCTAssertTrue(element("demoPill").exists)
        XCTAssertEqual(element("bandButton").label, "Band not connected", "No band in the simulator: red dot")
        XCTAssertTrue(element("tab-home").exists)
        XCTAssertTrue(element("tab-health").exists)
        XCTAssertTrue(element("coachBubble").exists)
        XCTAssertTrue(element("dayTitleButton").label.hasPrefix("TODAY"))
        screenshot("01-home-top")

        // At rest the sync banner waits above the header.
        let banner = element("syncBanner")
        let header = element("dayTitleButton")
        XCTAssertTrue(banner.exists)
        XCTAssertLessThan(banner.frame.maxY, header.frame.minY, "Banner waits above the header until you pull")
        XCTAssertLessThan(banner.frame.minY, 40, "Banner is tucked away at rest")

        // The arrows move between days.
        let title = element("dayTitleButton")
        XCTAssertFalse(element("nextDayButton").isEnabled, "Cannot go into the future")

        element("previousDayButton").tap()
        XCTAssertTrue(title.label.hasPrefix("YESTERDAY"))
        XCTAssertTrue(element("nextDayButton").isEnabled)
        screenshot("04-yesterday")

        element("nextDayButton").tap()
        XCTAssertTrue(title.label.hasPrefix("TODAY"))

        // Tapping the date opens the calendar.
        element("dayTitleButton").tap()
        XCTAssertTrue(app.buttons["Go to today"].waitForExistence(timeout: 15))
        screenshot("05-calendar")
        app.buttons["Go to today"].tap()
        XCTAssertTrue(element("dayTitleButton").label.hasPrefix("TODAY"))

        app.swipeUp()
        screenshot("02-home-middle")
        app.swipeUp()
        screenshot("03-home-bottom")
    }

    /// Shows the page as if pulled down (a test can't keep a finger down while it looks).
    func testPulledPageShowsSyncBanner() {
        let banner = element("syncBanner")
        XCTAssertTrue(banner.waitForExistence(timeout: 20))
        XCTAssertGreaterThan(banner.frame.minY, 60, "Pulling down uncovers the banner")
        XCTAssertTrue(banner.label.contains("Not synced yet"), "No band in the simulator, so it is not synced")
        screenshot("01b-sync-banner")
    }

    func testSleepPlannerOpensFromSleepCard() {
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 20))
        let labelBefore = alarm.label
        alarm.tap()
        XCTAssertTrue(element("closePlanner").waitForExistence(timeout: 20), "Sleep planner should open")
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
        XCTAssertTrue(element("wakeTimeDone").waitForExistence(timeout: 15))
        screenshot("08b-wake-time")
        element("wakeTimeDone").tap()

        element("closePlanner").tap()
        // Looking without changing keeps the same alarm.
        XCTAssertTrue(alarm.waitForExistence(timeout: 15))
        XCTAssertEqual(alarm.label, labelBefore)
    }

    func testBriefAndDetailPages() {
        let brief = element("briefCard")
        XCTAssertTrue(brief.waitForExistence(timeout: 20), "Morning brief or evening wrap under the rings")
        sleep(1)
        screenshot("14-home-brief")
        brief.tap()
        XCTAssertTrue(element("askAboutBrief").waitForExistence(timeout: 15))
        screenshot("14a-brief")
        element("closeBrief").tap()
        XCTAssertTrue(waitForGone(element("askAboutBrief"), timeout: 20))

        element("ring-SLEEP").tap()
        XCTAssertTrue(element("closeDetail").waitForExistence(timeout: 15))
        // The page's rows are combined for VoiceOver, so look for the row, not for a loose word.
        let efficiency = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'sleep efficiency'")).firstMatch
        XCTAssertTrue(efficiency.waitForExistence(timeout: 15))
        XCTAssertTrue(element("hypnogram").exists, "The night as a stage graph")
        XCTAssertTrue(element("sleepStages").exists, "Awake, Light, SWS and REM with time and %")
        sleep(1)
        screenshot("14b-sleep-detail")
        element("closeDetail").tap()
        XCTAssertTrue(waitForGone(element("closeDetail"), timeout: 20))

        element("ring-RECOVERY").tap()
        XCTAssertTrue(element("recoveryContributors").waitForExistence(timeout: 15))
        screenshot("14c-recovery-detail")
        element("closeDetail").tap()
        XCTAssertTrue(waitForGone(element("closeDetail"), timeout: 20))

        element("ring-STRAIN").tap()
        XCTAssertTrue(app.staticTexts["HEART RATE ZONES"].waitForExistence(timeout: 15))
        screenshot("14d-strain-detail")
        element("closeDetail").tap()
    }

    func testHealthTab() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 20))
        element("tab-health").tap()
        XCTAssertTrue(element("heartRateCard").waitForExistence(timeout: 15))
        XCTAssertTrue(element("healthMonitorCard").exists)
        XCTAssertTrue(element("stressMonitorCard").exists)
        sleep(1)
        screenshot("09-health")

        element("healthMonitorCard").tap()
        XCTAssertTrue(element("metric-RESP").waitForExistence(timeout: 15))
        XCTAssertTrue(element("metric-TEMP").exists)
        screenshot("09b-health-monitor")
        element("closeMonitor").tap()
        XCTAssertTrue(element("healthMonitorCard").waitForExistence(timeout: 15))

        element("tab-home").tap()
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 15))
    }

    /// A dashboard line opens its week: number, average and difference, and a bar chart.
    func testDashboardMetricShowsAWeek() {
        let row = element("dashboard-restingHeartRate")
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        for _ in 0..<8 where !(row.isHittable && row.frame.maxY < app.windows.firstMatch.frame.maxY - 140) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(element("metricBars").waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '30-DAY AVERAGE'")).firstMatch.exists)
        sleep(1)
        screenshot("18-metric-week")
        element("closeMetric").tap()
        XCTAssertTrue(waitForGone(element("closeMetric"), timeout: 20))
    }

    func testBodyTrendFromHealth() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 20))
        element("tab-health").tap()
        let card = element("bodyCard")
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        for _ in 0..<6 where !(card.isHittable && card.frame.maxY < app.windows.firstMatch.frame.maxY - 140) { app.swipeUp() }
        card.tap()
        XCTAssertTrue(element("bodyChart").waitForExistence(timeout: 15))
        sleep(1)
        screenshot("19-body")
        element("closeBody").tap()
        XCTAssertTrue(waitForGone(element("closeBody"), timeout: 20))
    }

    func testTrendsAndStressFromHealth() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 20))
        element("tab-health").tap()
        let trends = element("trendsCard")
        XCTAssertTrue(trends.waitForExistence(timeout: 15))
        for _ in 0..<4 where !trends.isHittable { app.swipeUp() }
        trends.tap()
        XCTAssertTrue(element("trendRange").waitForExistence(timeout: 15))
        sleep(1)
        screenshot("14e-trends")
        element("closeDetail").tap()
    }

    func testTrainingTab() {
        XCTAssertTrue(element("tab-training").waitForExistence(timeout: 20))
        element("tab-training").tap()
        XCTAssertTrue(element("trainingHeadline").waitForExistence(timeout: 15))
        sleep(1)
        screenshot("16-training-top")
        app.swipeUp()
        screenshot("16b-training-week")

        // A day of the week opens its editor with an Add menu.
        let tuesday = element("weekday-2")
        for _ in 0..<3 where !tuesday.isHittable { app.swipeUp() }
        tuesday.tap()
        XCTAssertTrue(element("addSession").waitForExistence(timeout: 15))
        screenshot("16c-training-day-editor")
        app.swipeDown(velocity: .fast)

        // The exercise library.
        let library = element("exerciseLibrary")
        for _ in 0..<3 where !library.isHittable { app.swipeUp() }
        library.tap()
        XCTAssertTrue(element("movement-box-jump").waitForExistence(timeout: 15))
        element("movement-box-jump").tap()
        screenshot("16d-exercises")
        element("back").tap()

        // A stretch routine plays step by step.
        for _ in 0..<4 { app.swipeDown() }
        let routine = element("routine-hips")
        for _ in 0..<3 where !routine.isHittable { app.swipeUp() }
        routine.tap()
        XCTAssertTrue(element("startRoutine").waitForExistence(timeout: 15))
        screenshot("16e-routine")
        element("startRoutine").tap()
        XCTAssertTrue(element("playerPhase").waitForExistence(timeout: 15))
        XCTAssertEqual(element("playerPhase").label, "GET READY")
        element("nextStretch").tap()
        screenshot("16f-stretch-player")
        element("closePlayer").tap()
        XCTAssertTrue(element("startRoutine").waitForExistence(timeout: 15))
    }
}
