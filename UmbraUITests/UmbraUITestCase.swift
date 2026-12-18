import XCTest

/// Opens the real app in the simulator, taps through it and saves screenshots.
/// Tests are split into several classes so CI can run them side by side on simulator clones
/// (Xcode runs tests in parallel per class, never inside one class).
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
        if app.launchArguments == ["-UITests"] {
            let ready = NSPredicate(format: "hittable == true")
            let header = app.descendants(matching: .any)["dayTitleButton"].firstMatch
            _ = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: header)], timeout: 30)
        }
    }

    /// Waits until an element is gone.
    func waitForGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    /// Closes the Coach sheet (waits for the chat to settle, taps again if the first tap was swallowed).
    func closeCoach() -> Bool {
        let close = element("closeCoach")
        sleep(1)
        close.tap()
        if waitForGone(close, timeout: 3) { return true }
        if close.exists { close.tap() }
        return waitForGone(close, timeout: 5)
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
