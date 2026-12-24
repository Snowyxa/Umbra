import XCTest

/// Not a test of the app: the calm walk through Umbra that is filmed for the README video.
/// Skipped in every normal run. Only .github/workflows/tutorial.yml switches it on.
///
/// Each `shot` has a name that tutorial/tutorial.json uses. Screen changed? Change the step here.
/// The "TOUR|" lines tell tutorial/make_video.py when each shot starts and where was tapped.
final class TutorialTour: UmbraUITestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["UMBRA_TOUR"] == "1", "Only for the tutorial video")
        continueAfterFailure = false
        app = XCUIApplication()
        start()
    }

    private func start() {
        // -UITests: demo data. -SplashTest: animations stay on.
        app.launchArguments = ["-UITests", "-SplashTest"]
        app.launch()
        XCTAssertTrue(waitForGone(element("splash"), timeout: 60), "The splash ends")
        let ready = NSPredicate(format: "hittable == true")
        let header = XCTNSPredicateExpectation(predicate: ready, object: element("dayTitleButton"))
        XCTAssertEqual(XCTWaiter.wait(for: [header], timeout: 30), .completed, "Home is ready")
    }

    func testTour() {
        // Home
        shot("home")
        shot("home-more") { self.scroll(up: true) }
        scroll(up: false)

        // Sleep
        tap("ring-SLEEP")
        shot("sleep")
        see("sleepStages")
        shot("sleep-more") { self.scroll(up: true) }
        close("closeDetail")

        // Recovery and strain
        tap("ring-RECOVERY")
        shot("recovery")
        see("recoveryContributors")
        close("closeDetail")
        tap("ring-STRAIN")
        shot("strain")
        close("closeDetail")

        // Health
        tap("tab-health")
        shot("health")
        see("heartRateCard")
        tap("healthMonitorCard")
        shot("health-monitor")
        close("closeMonitor")

        // Training
        tap("tab-training")
        shot("training")
        see("trainingHeadline")
        tap("section-stretching")
        let routine = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 15), "A stretch routine")
        tapScrolling(routine.identifier)
        see("startRoutine")
        element("startRoutine").tap()
        see("playerPhase")
        tap("nextStretch")
        shot("stretch")
        close("closePlayer")
        // A fresh start: the routine page covers the tabs.
        app.terminate()
        start()

        // Kitchen
        see("tab-kitchen")
        tap("tab-kitchen")
        shot("kitchen")
        tap("recipe-Crispy Chicken Rice Bowl")
        shot("recipe")
        see("servingsUp")
        tap("servingsUp")
        shot("servings")
        element("closeRecipe").tap()

        // Coach
        see("coachBubble")
        tap("coachBubble")
        shot("coach")
        see("companionInput")
        tap("chip-Set my alarm to 7:30")
        shot("coach-reply")
        XCTAssertTrue(text(containing: "alarm is set for").waitForExistence(timeout: 15), "The Coach answers")

        // Advanced. A fresh start each time a sheet or sub-page would be in the way.
        app.terminate()
        start()

        // Sleep planner and alarm
        tap("alarmButton")
        see("alarmToggle")
        shot("planner")
        close("closePlanner")

        // Logbook and injuries
        tap("tab-training")
        see("trainingHeadline")
        tapScrolling("logbook", expect: "back")
        shot("logbook")
        element("back").tap()
        see("section-injuries")
        tap("section-injuries")
        shot("injuries")
        tap("spot-kneeleft")
        see("saveInjury")
        shot("pain")
        app.terminate()
        start()

        // Themes and data
        tap("profileButton")
        see("closeProfile")
        tapScrolling("settingsAppearance")
        see("theme-sakura")
        shot("themes")
        tap("theme-sakura")
        shot("theme-on")
        close("closeSettingsPage")
        tapScrolling("settingsData")
        see("closeSettingsPage")
        shot("data")
        close("closeSettingsPage")
        close("closeProfile")

        // Band
        tap("bandButton")
        see("bandHeader")
        shot("band")
        tap("bandAdvanced")
        see("row-Firmware")
        shot("band-advanced")
        print("TOUR|done|\(Date().timeIntervalSince1970)")
    }

    // MARK: Steps

    /// Marks the start of a shot and leaves the screen alone long enough to film it.
    private func shot(_ name: String, _ move: (() -> Void)? = nil) {
        print("TOUR|shot|\(name)|\(Date().timeIntervalSince1970)")
        if let move {
            Thread.sleep(forTimeInterval: 1)
            move()
        }
        Thread.sleep(forTimeInterval: 5)
    }

    /// Taps, and notes where on the screen, so the video can show a dot there.
    private func tap(_ identifier: String) {
        let target = element(identifier)
        XCTAssertTrue(target.waitForExistence(timeout: 15), "\(identifier) exists")
        let screen = app.windows.firstMatch.frame
        let spot = target.frame
        target.tap()
        print("TOUR|tap|\(Date().timeIntervalSince1970)|\(spot.midX / screen.width)|\(spot.midY / screen.height)")
    }

    private func see(_ identifier: String) {
        XCTAssertTrue(element(identifier).waitForExistence(timeout: 15), "\(identifier) is on screen")
    }

    /// One slow swipe.
    private func scroll(up: Bool) {
        let window = app.windows.firstMatch
        let low = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        let high = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        let (from, to) = up ? (low, high) : (high, low)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
    }
}
