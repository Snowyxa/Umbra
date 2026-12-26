import XCTest

/// Opens the real app in the simulator, taps through it and saves screenshots.
///
/// Rules that keep this fast and useful:
/// - Numbers, texts and decisions are tested in UmbraKit and RecipeKit (milliseconds). Here we only check
///   that the screens open, connect and save.
/// - Starting the app is the slow part, so one test walks through a whole area.
/// - Animations are off (`AppModel.skipsAnimations`), so never `sleep`: wait for the thing you need.
/// - Wait with `appears`, `open` and `waitForGone`, not with `waitForExistence`: that one always loses a
///   second before its first look, also when the thing is already there.
/// - Every question to the screen (`exists`, `label`, `frame`) costs about a second on GitHub's Macs.
///   For several things at once, ask once with `identifiersOnScreen()`.
class UmbraUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// Tests that need the app started differently. Launching once with the right arguments
    /// saves a whole extra launch per test.
    private static let launchExtras: [String: [String]] = [
        "testSplashThenCoachOffersUmbraAI": ["-SplashTest", "-ShowModelPrompt"],
        "testSetupAsksThenOpensUmbra": ["-SetupTest"],
    ]

    /// "testHealthPages" out of XCTest's "-[PagesUITests testHealthPages]".
    private var testName: String { name.split(separator: " ").last.map { String($0.dropLast()) } ?? "test" }

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITests"] + (Self.launchExtras[testName] ?? [])
        app.launch()
        // Wait until the app has finished its launch animation and can be tapped.
        // (Not for the splash test, which wants to see that animation.)
        if !app.launchArguments.contains("-SplashTest") && !app.launchArguments.contains("-SetupTest") {
            let header = element("dayTitleButton")
            if !(header.exists && header.isHittable) { _ = holds("hittable == true", for: header, timeout: 30) }
        }
    }

    /// When a test fails, keep a screenshot ("FAIL-<test>") and print what was on screen to the CI log.
    override func tearDownWithError() throws {
        if let run = testRun, run.totalFailureCount > 0, let app {
            screenshot("FAIL-" + testName)
            print("UI TREE at failure of \(testName):\n" + app.debugDescription)
        }
        try super.tearDownWithError()
    }

    /// True as soon as the element is there. Looks right away, and only waits when it isn't there yet.
    func appears(_ element: XCUIElement, timeout: TimeInterval = 15) -> Bool {
        element.exists || element.waitForExistence(timeout: timeout)
    }

    /// Waits until an element is gone.
    func waitForGone(_ element: XCUIElement, timeout: TimeInterval = 15) -> Bool {
        !element.exists || holds("exists == false", for: element, timeout: timeout)
    }

    /// Waits until something about an element (or a list of them) is true, written as a predicate.
    func holds(_ condition: String, for object: Any, timeout: TimeInterval = 15) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: condition), object: object)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Swipes up until the element can be tapped. For pages without the floating tab bar; `tapScrolling` is for the rest.
    func swipeUp(to element: XCUIElement) {
        for _ in 0..<4 where !element.isHittable { app.swipeUp() }
    }

    /// Closes the Coach sheet (waits for the chat to settle, taps again if the first tap was swallowed).
    func closeCoach() -> Bool {
        let close = element("closeCoach")
        close.tap()
        if waitForGone(close, timeout: 8) { return true }
        if close.exists { close.tap() }
        return waitForGone(close, timeout: 15)
    }

    /// Scrolls until the element sits clear of the floating tab bar, then taps it.
    /// The bar floats over every page (Profile too), so a row behind it looks tappable but the tap
    /// lands on a tab instead. That's what broke testProfileOpens once the Profile logo grew.
    /// With `expect` it also waits for what should open, and taps once more when a slow Mac lost the tap.
    func tapScrolling(_ identifier: String, expect result: String? = nil, maxDrags: Int = 14) {
        let target = element(identifier)
        XCTAssertTrue(appears(target), "\(identifier) exists")
        let window = app.windows.firstMatch
        let screen = window.frame
        // The tab bar and its shadow take the bottom ~130 pt; the header (with Training's switch) the top ~170 pt.
        let top: CGFloat = 170, bottom = screen.maxY - 130
        var frame = target.frame
        // The first row of a short header page sits above that line and can't come any lower. Then it's fine
        // where it is, as long as it can be tapped.
        var isAtPageTop = false
        func isClear() -> Bool { (frame.minY > top && frame.maxY < bottom) || isAtPageTop }
        // Where it was after every drag, so a failure says whether the page moved at all.
        var path = [frame]
        // A page can slide on after a drag. When it shot past, the next drag is half as strong.
        var strength: CGFloat = 1, wentDown: Bool?
        for _ in 0..<maxDrags where !isClear() {
            // Drag exactly as far as needed, at most half a screen. Holding still at the end stops the page
            // dead: a tap on a page that still slides only stops the sliding, and the row never opens.
            let limit = screen.height * 0.5
            let missing = frame.midY - (top + bottom) / 2
            if let wentDown, wentDown != (missing > 0) { strength /= 2 }
            wentDown = missing > 0
            var distance = min(limit, max(-limit, missing * strength))
            if abs(distance) < 30 { distance = distance < 0 ? -30 : 30 }
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: distance > 0 ? 0.7 : 0.25))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: .fast, thenHoldForDuration: 0.1)
            let before = frame
            frame = target.frame
            path.append(frame)
            isAtPageTop = missing < 0 && frame.minY <= top && abs(frame.minY - before.minY) < 1 && target.isHittable
        }
        XCTAssertTrue(isClear(), "\(identifier) is on screen and clear of the tab bar (between \(top) and \(bottom)). Top and height after each drag: "
            + path.map { "\(Int($0.minY))+\(Int($0.height))" }.joined(separator: ", "))
        target.tap()
        if let result { XCTAssertTrue(opened(result, by: target), "\(identifier) opens \(result)") }
    }

    /// Taps something and waits for what should appear. Fails with both names, so the log says what broke.
    func open(_ identifier: String, expect result: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element(identifier)
        XCTAssertTrue(appears(target), "\(identifier) exists", file: file, line: line)
        target.tap()
        XCTAssertTrue(opened(result, by: target), "\(identifier) opens \(result)", file: file, line: line)
    }

    /// Waits for what a tap should open. A slow Mac sometimes loses a tap, so it taps once more when
    /// nothing came and the button is still there to tap.
    private func opened(_ result: String, by target: XCUIElement) -> Bool {
        if appears(element(result)) { return true }
        if target.exists, target.isHittable { target.tap() }
        return appears(element(result))
    }

    /// Taps a close button and waits until its page is gone.
    func close(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        element(identifier).tap()
        XCTAssertTrue(waitForGone(element(identifier)), "\(identifier) closes its page", file: file, line: line)
    }

    /// Anything on screen whose text contains this.
    func text(containing text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// The identifiers of everything on screen, from one look instead of one look per element.
    func identifiersOnScreen() throws -> Set<String> {
        var found = Set<String>()
        var queue: [XCUIElementSnapshot] = try [app.snapshot()]
        while let next = queue.popLast() {
            found.insert(next.identifier)
            queue += next.children
        }
        return found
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
