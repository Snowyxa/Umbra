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
        // -UITests: demo data. -SplashTest: animations stay on. -Tour: a full month of it, and the cat flies.
        app.launchArguments = ["-UITests", "-SplashTest", "-Tour"]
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
        slideIntoView("chip-How was this week compared to last week?")
        tap("chip-How was this week compared to last week?")
        shot("coach-reply")
        XCTAssertTrue(text(containing: "Averages of").waitForExistence(timeout: 15), "The Coach looks back")
        XCTAssertTrue(closeCoach())

        // Profile, with the cat. Last: she never stops flying, and the robot can't tap on a moving screen.
        tap("tab-home")
        tap("profileButton")
        shot("profile")
        // Longer than the scene, because the film can lose seconds.
        Thread.sleep(forTimeInterval: 25)
        XCTAssertEqual(app.state, .runningForeground, "Umbra is still open while the cat flies")
        print("TOUR|done|\(Date().timeIntervalSince1970)")
    }

    // MARK: Steps

    /// Marks the start of a shot and leaves the screen alone long enough to film it.
    private func shot(_ name: String, _ move: (() -> Void)? = nil) {
        print("TOUR|shot|\(name)|\(Date().timeIntervalSince1970)")
        photo(name, "early")
        if let move {
            Thread.sleep(forTimeInterval: 1)
            move()
        }
        Thread.sleep(forTimeInterval: 5.5)
        photo(name, "late")
    }

    /// A real screenshot. The camera's clock jumps on a busy Mac, so the video finds each shot in the film by these.
    private func photo(_ name: String, _ moment: String) {
        guard let folder = ProcessInfo.processInfo.environment["UMBRA_PHOTOS"] else { return }
        let time = Date().timeIntervalSince1970
        let picture = XCUIScreen.main.screenshot().pngRepresentation
        do {
            try picture.write(to: URL(fileURLWithPath: folder).appendingPathComponent("\(name)-\(moment).png"))
            print("TOUR|photo|\(name)-\(moment)|\((time + Date().timeIntervalSince1970) / 2)")
        } catch {
            XCTFail("Could not save the photo \(name): \(error)")
        }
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

    /// The example questions sit in a row that is wider than the screen: slide it until this one shows.
    private func slideIntoView(_ identifier: String) {
        let target = element(identifier)
        let window = app.windows.firstMatch
        let width = window.frame.width
        for _ in 0..<6 {
            let spot = target.frame
            if spot.minX >= 0, spot.maxX <= width { return }
            let distance = min(width * 0.7, spot.minX - 30)
            let start = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: width * 0.88, dy: spot.midY))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -distance, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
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
