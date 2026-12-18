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

    /// Closes the Coach sheet (waits for the chat to settle, taps again if the first tap was swallowed).
    private func closeCoach() -> Bool {
        let close = element("closeCoach")
        sleep(1)
        close.tap()
        if waitForGone(close, timeout: 3) { return true }
        if close.exists { close.tap() }
        return waitForGone(close, timeout: 5)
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
        XCTAssertTrue(element("coachBubble").exists)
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

        // Body fat from the gym scale makes the resting burn use fat-free mass.
        let fat = element("row-Body fat")
        for _ in 0..<4 where !fat.isHittable { app.swipeUp() }
        let before = element("restingBurn").label
        fat.tap()
        let fatWheel = app.pickerWheels.firstMatch
        XCTAssertTrue(fatWheel.waitForExistence(timeout: 5))
        fatWheel.adjust(toPickerWheelValue: "12.0 %")
        app.buttons["Done"].tap()
        XCTAssertTrue(fat.label.contains("12.0"))
        XCTAssertNotEqual(element("restingBurn").label, before, "Resting burn changes with body fat")
        screenshot("06c-profile-body")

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
        let renamed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS[c] 'one'"), object: element("bandName"))
        XCTAssertEqual(XCTWaiter.wait(for: [renamed], timeout: 5), .completed, element("bandName").label)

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

    func testTrainingTab() {
        XCTAssertTrue(element("tab-training").waitForExistence(timeout: 10))
        element("tab-training").tap()
        XCTAssertTrue(element("trainingHeadline").waitForExistence(timeout: 5))
        sleep(1)
        screenshot("16-training-top")
        app.swipeUp()
        screenshot("16b-training-week")

        // A day of the week opens its editor with an Add menu.
        let tuesday = element("weekday-2")
        for _ in 0..<3 where !tuesday.isHittable { app.swipeUp() }
        tuesday.tap()
        XCTAssertTrue(element("addSession").waitForExistence(timeout: 5))
        screenshot("16c-training-day-editor")
        app.swipeDown(velocity: .fast)

        // The exercise library.
        let library = element("exerciseLibrary")
        for _ in 0..<3 where !library.isHittable { app.swipeUp() }
        library.tap()
        XCTAssertTrue(element("movement-box-jump").waitForExistence(timeout: 5))
        element("movement-box-jump").tap()
        screenshot("16d-exercises")
        element("back").tap()

        // A stretch routine plays step by step.
        for _ in 0..<4 { app.swipeDown() }
        let routine = element("routine-hips")
        for _ in 0..<3 where !routine.isHittable { app.swipeUp() }
        routine.tap()
        XCTAssertTrue(element("startRoutine").waitForExistence(timeout: 5))
        screenshot("16e-routine")
        element("startRoutine").tap()
        XCTAssertTrue(element("playerPhase").waitForExistence(timeout: 5))
        XCTAssertEqual(element("playerPhase").label, "GET READY")
        element("nextStretch").tap()
        screenshot("16f-stretch-player")
        element("closePlayer").tap()
        XCTAssertTrue(element("startRoutine").waitForExistence(timeout: 5))
    }

    func testCoachBubbleOpensOnEveryTab() {
        XCTAssertTrue(element("tab-training").waitForExistence(timeout: 10))
        element("tab-training").tap()
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 5))
        element("coachBubble").tap()
        XCTAssertTrue(element("closeCoach").waitForExistence(timeout: 5))
        screenshot("17-coach-sheet")
        XCTAssertTrue(closeCoach())
        XCTAssertTrue(element("trainingHeadline").exists, "Back on the same tab")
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
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 10))
        element("coachBubble").tap()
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
        XCTAssertTrue(closeCoach())
        element("tab-home").tap()
        let alarm = element("alarmButton")
        XCTAssertTrue(alarm.waitForExistence(timeout: 5))
        XCTAssertTrue(alarm.label.contains("7:30"), alarm.label)
    }

    func testAddEditAndDeleteAnActivity() {
        let add = element("addActivityButton")
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        sleep(1)
        // Demo days can already have tennis today, so count the tennis rows while Home is on screen.
        let tennisRows = app.descendants(matching: .any).matching(identifier: "activity-tennis")
        let before = tennisRows.count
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
        let deleted = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == %d", before), object: tennisRows)
        XCTAssertEqual(XCTWaiter.wait(for: [deleted], timeout: 15), .completed, "Deleted")
    }

    func testCompanionLogsAnActivity() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 10))
        element("coachBubble").tap()
        XCTAssertTrue(element("companionMic").waitForExistence(timeout: 5), "Microphone button when the field is empty")
        XCTAssertTrue(element("companionStatus").exists)
        element("chip-I slept from 23:30 to 7:15").tap()
        let added = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Added sleep'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5))
        element("newChat").tap()
        XCTAssertTrue(waitForGone(added), "A new chat starts empty")
    }

    // MARK: Kitchen

    func testKitchenRecipeBoxAndRecipePage() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 10))
        element("tab-kitchen").tap()
        let bowl = element("recipe-Crispy Chicken Rice Bowl")
        XCTAssertTrue(bowl.waitForExistence(timeout: 5), "Sample recipes show in the grid")
        XCTAssertTrue(element("recipeSearch").exists)
        sleep(1)
        screenshot("12-kitchen")

        // Folders filter the grid.
        element("folder-Breakfast").tap()
        XCTAssertTrue(element("recipe-Overnight Oats").waitForExistence(timeout: 5))
        XCTAssertTrue(waitForGone(bowl), "Breakfast hides the rice bowl")
        element("folder-All").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 5))

        // Search.
        let search = element("recipeSearch")
        search.tap()
        sleep(1)
        search.typeText("banana")
        XCTAssertEqual(search.value as? String, "banana", "Typed into the search field")
        XCTAssertTrue(element("recipe-Banana Bread").waitForExistence(timeout: 5))
        XCTAssertTrue(waitForGone(bowl, timeout: 10), "Search hides the rice bowl")
        app.buttons["Clear search"].firstMatch.tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 10))

        // Recipe page: servings stepper rescales.
        bowl.tap()
        XCTAssertTrue(element("recipeTitle").waitForExistence(timeout: 5))
        XCTAssertEqual(element("servingsCount").label, "2")
        element("servingsUp").tap()
        element("servingsUp").tap()
        XCTAssertEqual(element("servingsCount").label, "4")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '300g rice'")).firstMatch.waitForExistence(timeout: 5),
                      "150 g rice doubles to 300 g")
        screenshot("12b-recipe-ingredients")

        element("tab-directions").tap()
        XCTAssertTrue(element("step-1").waitForExistence(timeout: 5))
        screenshot("12c-recipe-directions")

        // I ate this → shows in Health.
        element("ateThis").tap()
        XCTAssertTrue(app.staticTexts["ADDED TO TODAY"].waitForExistence(timeout: 5))
        element("closeRecipe").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 5))
        element("tab-health").tap()
        XCTAssertTrue(element("mealsCard").waitForExistence(timeout: 5))
        let meal = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Crispy Chicken Rice Bowl'")).firstMatch
        XCTAssertTrue(meal.waitForExistence(timeout: 5), "The meal shows in Health")
        sleep(1)
        screenshot("12d-health-meals")
    }

    func testKitchenOwnFoldersAndDragging() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 10))
        element("tab-kitchen").tap()
        let bowl = element("recipe-Crispy Chicken Rice Bowl")
        XCTAssertTrue(bowl.waitForExistence(timeout: 5))

        // + next to the folders makes a new one.
        element("addFolder").tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Weeknight")
        app.alerts.buttons["Create"].firstMatch.tap()
        let weeknight = element("folder-Weeknight")
        XCTAssertTrue(weeknight.waitForExistence(timeout: 5), "The new folder shows next to the others")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Nothing here yet'")).firstMatch.waitForExistence(timeout: 5),
                      "A new folder starts empty")

        // Put a recipe in the folder from its menu. (Dragging works on a real iPhone, but the
        // simulator can't drive SwiftUI drag and drop from a test.)
        element("folder-All").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 5))
        bowl.tap()
        XCTAssertTrue(element("recipeMore").waitForExistence(timeout: 5))
        element("recipeMore").tap()
        app.buttons["Move to folder"].firstMatch.tap()
        app.buttons["Weeknight"].firstMatch.tap()
        element("closeRecipe").tap()
        XCTAssertTrue(weeknight.waitForExistence(timeout: 5))
        weeknight.tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 5), "The rice bowl is in Weeknight now")
        XCTAssertTrue(waitForGone(element("recipe-Overnight Oats")), "Other recipes stay out")
        sleep(1)
        screenshot("12e-kitchen-folders")
    }

    func testKitchenAddPage() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 10))
        element("tab-kitchen").tap()
        element("addRecipe").tap()
        XCTAssertTrue(element("recipeLink").waitForExistence(timeout: 5))
        XCTAssertTrue(element("saveRecipe").exists)
        screenshot("12e-add-recipe")
        element("closeAddRecipe").tap()
        XCTAssertTrue(waitForGone(element("recipeLink"), timeout: 10))
    }

    func testKitchenSwitchedOffHidesEverything() {
        app.terminate()
        app.launchArguments = ["-UITests", "-KitchenOff"]
        app.launch()
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 30))
        XCTAssertFalse(element("tab-kitchen").exists, "No Kitchen tab when it's off")
        element("tab-health").tap()
        XCTAssertTrue(element("heartRateCard").waitForExistence(timeout: 5))
        XCTAssertFalse(element("mealsCard").exists, "No meals in Health when it's off")

        // Switching it back on in Profile brings the tab back.
        element("tab-home").tap()
        element("profileButton").tap()
        let toggle = element("kitchenToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        for _ in 0..<6 where !toggle.isHittable { app.swipeUp() }
        screenshot("12f-profile-kitchen-switch")
        // Tap the switch knob itself (a plain tap on the row's middle can miss it).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1", "Kitchen is on")
        element("closeProfile").tap()
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 5))
    }

    // MARK: Umbra AI offer

    func testCoachNeedsUmbraAI() {
        app.terminate()
        app.launchArguments = ["-UITests", "-ShowModelPrompt"]
        app.launch()
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 30))
        element("coachBubble").tap()
        XCTAssertTrue(element("downloadModel").waitForExistence(timeout: 10), "The Coach asks to download the model first")
        XCTAssertFalse(element("companionInput").exists, "No chat until the model is there")
        sleep(1)
        screenshot("13-umbra-ai-offer")
    }

    // MARK: Insights

    func testBriefAndDetailPages() {
        let brief = element("briefCard")
        XCTAssertTrue(brief.waitForExistence(timeout: 10), "Morning brief or evening wrap under the rings")
        sleep(1)
        screenshot("14-home-brief")
        brief.tap()
        XCTAssertTrue(element("askAboutBrief").waitForExistence(timeout: 5))
        screenshot("14a-brief")
        element("closeBrief").tap()
        XCTAssertTrue(waitForGone(element("askAboutBrief"), timeout: 10))

        element("ring-SLEEP").tap()
        XCTAssertTrue(element("closeDetail").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["EFFICIENCY"].waitForExistence(timeout: 5))
        sleep(1)
        screenshot("14b-sleep-detail")
        element("closeDetail").tap()
        XCTAssertTrue(waitForGone(element("closeDetail"), timeout: 10))

        element("ring-RECOVERY").tap()
        XCTAssertTrue(app.staticTexts["AGAINST YOUR 30-DAY NORMAL"].waitForExistence(timeout: 5))
        screenshot("14c-recovery-detail")
        element("closeDetail").tap()
        XCTAssertTrue(waitForGone(element("closeDetail"), timeout: 10))

        element("ring-STRAIN").tap()
        XCTAssertTrue(app.staticTexts["HEART RATE ZONES"].waitForExistence(timeout: 5))
        screenshot("14d-strain-detail")
        element("closeDetail").tap()
    }

    func testTrendsAndStressFromHealth() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 10))
        element("tab-health").tap()
        let trends = element("trendsCard")
        XCTAssertTrue(trends.waitForExistence(timeout: 5))
        for _ in 0..<4 where !trends.isHittable { app.swipeUp() }
        trends.tap()
        XCTAssertTrue(element("trendRange").waitForExistence(timeout: 5))
        sleep(1)
        screenshot("14e-trends")
        element("closeDetail").tap()
    }

    func testCompanionRemembersAndMemoryPageShowsIt() {
        XCTAssertTrue(element("coachBubble").waitForExistence(timeout: 10))
        element("coachBubble").tap()
        let input = element("companionInput")
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Remember that I play tennis on weekends")
        element("companionSend").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Got it'")).firstMatch.waitForExistence(timeout: 5))

        XCTAssertTrue(closeCoach())
        element("tab-home").tap()
        element("profileButton").tap()
        let row = element("memoryRow")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        let fact = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'I play tennis on weekends'")).firstMatch
        XCTAssertTrue(fact.waitForExistence(timeout: 5), "The fact shows in What Umbra knows")
        sleep(1)
        screenshot("15-memory")
    }
}
