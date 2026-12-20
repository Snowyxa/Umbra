import XCTest

/// Opens the real app in the simulator, taps through it and saves screenshots.
/// Tests are grouped by area. (Parallel simulator clones were tried: GitHub's Intel Macs can't boot two reliably.)
class UmbraUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// Tests that need the app started differently. Launching once with the right arguments
    /// saves a whole extra launch per test.
    private static let launchExtras: [String: String] = [
        "testSplashPlaysThenShowsHome": "-SplashTest",
        "testPulledPageShowsSyncBanner": "-PulledBanner",
        "testKitchenSwitchedOffHidesEverything": "-KitchenOff",
        "testCoachNeedsUmbraAI": "-ShowModelPrompt",
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        let testName = name.split(separator: " ").last.map { String($0.dropLast()) } ?? ""
        app.launchArguments = ["-UITests"] + (Self.launchExtras[testName].map { [$0] } ?? [])
        app.launch()
        // Wait until the app has finished its launch animation and can be tapped.
        // (Not for the splash test, which wants to see that animation.)
        if !app.launchArguments.contains("-SplashTest") {
            let ready = NSPredicate(format: "hittable == true")
            let header = app.descendants(matching: .any)["dayTitleButton"].firstMatch
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: header)], timeout: 30)
        }
    }

    /// When a test fails, keep a screenshot ("FAIL-<test>") and print what was on screen to the CI log.
    override func tearDownWithError() throws {
        if let run = testRun, run.totalFailureCount > 0, let app {
            let testName = name.split(separator: " ").last.map { String($0.dropLast()) } ?? "test"
            screenshot("FAIL-" + testName)
            print("UI TREE at failure of \(testName):\n" + app.debugDescription)
        }
        try super.tearDownWithError()
    }

    /// Waits until an element is gone.
    func waitForGone(_ element: XCUIElement, timeout: TimeInterval = 15) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    /// Closes the Coach sheet (waits for the chat to settle, taps again if the first tap was swallowed).
    func closeCoach() -> Bool {
        let close = element("closeCoach")
        sleep(1)
        close.tap()
        if waitForGone(close, timeout: 8) { return true }
        if close.exists { close.tap() }
        return waitForGone(close, timeout: 15)
    }

    /// Scrolls until the element sits clear of the floating tab bar, then taps it.
    /// The bar floats over every page (Profile too), so a row behind it looks tappable but the tap
    /// lands on a tab instead. That's what broke testProfileOpens once the Profile logo grew.
    func tapScrolling(_ identifier: String, maxSwipes: Int = 6) {
        let target = element(identifier)
        XCTAssertTrue(target.waitForExistence(timeout: 15), "\(identifier) exists")
        let screen = app.windows.firstMatch.frame
        // The tab bar and its shadow take the bottom ~130 pt; the header the top ~110 pt.
        let safe = screen.insetBy(dx: 0, dy: 0).divided(atDistance: 130, from: .maxYEdge).remainder
        func clear() -> Bool { target.isHittable && target.frame.maxY < safe.maxY && target.frame.minY > 110 }
        for _ in 0..<maxSwipes where !clear() {
            // A short drag so the row doesn't fly past the top.
            let start = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -220)))
        }
        XCTAssertTrue(clear(), "\(identifier) is on screen and clear of the tab bar")
        target.tap()
    }

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
