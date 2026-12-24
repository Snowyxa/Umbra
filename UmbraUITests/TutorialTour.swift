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
        // -UITests: demo data. -SplashTest: animations stay on. -FlyingCat: she flies, which normal tests don't want.
        app.launchArguments = ["-UITests", "-SplashTest", "-FlyingCat"]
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

        // Sleep and recovery
        tap("ring-SLEEP")
        shot("sleep")
        see("sleepStages")
        shot("sleep-more") { self.scroll(up: true) }
        close("closeDetail")
        tap("ring-RECOVERY")
        shot("recovery")
        see("recoveryContributors")
        close("closeDetail")

        // Health
        tap("tab-health")
        shot("health")
        see("heartRateCard")

        // Training
        tap("tab-training")
        shot("training")
        see("trainingHeadline")
        tap("section-stretching")
        shot("stretching")

        // Kitchen
        tap("tab-kitchen")
        shot("kitchen")
        tap("recipe-Crispy Chicken Rice Bowl")
        shot("recipe")
        see("closeRecipe")
        element("closeRecipe").tap()

        // Coach
        see("coachBubble")
        tap("coachBubble")
        shot("coach")
        see("companionInput")
        tap("chip-How was this week compared to last week?")
        shot("coach-reply")
        XCTAssertTrue(text(containing: "Average recovery").waitForExistence(timeout: 15), "The Coach looks back")
        XCTAssertTrue(closeCoach())

        // Profile, with the cat. Last: she never stops flying, and the robot can't tap on a moving screen.
        tap("tab-home")
        tap("profileButton")
        shot("profile")
        Thread.sleep(forTimeInterval: 8)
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
