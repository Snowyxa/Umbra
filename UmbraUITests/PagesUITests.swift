import XCTest

/// Start-up and the pages behind Home: details, Health and Training.
final class PagesUITests: UmbraUITestCase {
    func testSplashPlaysThenShowsHome() {
        XCTAssertTrue(element("splash").waitForExistence(timeout: 15), "Splash should show on launch")
        screenshot("00-splash")
        XCTAssertTrue(waitForGone(element("splash")))
        XCTAssertTrue(element("dayTitleButton").waitForExistence(timeout: 15))
    }

    func testBriefAndDetailPages() {
        open("briefCard", expect: "askAboutBrief")
        close("closeBrief")

        open("ring-SLEEP", expect: "sleepStages")
        XCTAssertTrue(element("hypnogram").exists, "The night as a stage graph")
        XCTAssertTrue(text(containing: "sleep efficiency").exists)
        screenshot("14b-sleep-detail")
        close("closeDetail")

        open("ring-RECOVERY", expect: "recoveryContributors")
        screenshot("14c-recovery-detail")
        close("closeDetail")

        open("ring-STRAIN", expect: "closeDetail")
        XCTAssertTrue(text(containing: "HEART RATE ZONES").waitForExistence(timeout: 15))
        screenshot("14d-strain-detail")
        close("closeDetail")
    }

    func testHealthPages() {
        open("tab-health", expect: "heartRateCard")
        XCTAssertTrue(element("stressMonitorCard").exists)
        screenshot("09-health")

        open("healthMonitorCard", expect: "metric-RESP")
        XCTAssertTrue(element("metric-TEMP").exists)
        screenshot("09b-health-monitor")
        close("closeMonitor")

        tapScrolling("trendsCard")
        XCTAssertTrue(element("trendRange").waitForExistence(timeout: 15))
        close("closeDetail")

        // Weight over time, and logging a new weigh-in.
        tapScrolling("bodyCard")
        XCTAssertTrue(element("bodyChart").waitForExistence(timeout: 15))
        screenshot("19-body")
        open("logWeight", expect: "saveWeight")
        element("saveWeight").tap()
        XCTAssertTrue(waitForGone(element("saveWeight")), "Saved")
        close("closeBody")
    }

    func testTrainingTab() {
        open("tab-training", expect: "trainingHeadline")
        screenshot("16-training-top")

        // A stretch routine plays step by step.
        let routine = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(routine.waitForExistence(timeout: 15))
        routine.tap()
        open("startRoutine", expect: "playerPhase")
        XCTAssertEqual(element("playerPhase").label, "GET READY")
        element("nextStretch").tap()
        screenshot("16f-stretch-player")
        close("closePlayer")
        XCTAssertTrue(element("startRoutine").waitForExistence(timeout: 15))
    }

    /// Log a sore knee, find a likely cause, and see it back in the log.
    func testInjuryLogAndBodyCheck() {
        open("tab-training", expect: "bendMeter")
        tapScrolling("injuryLog")
        open("spot-kneeleft", expect: "saveInjury")
        XCTAssertFalse(element("saveInjury").isEnabled, "First say how much it hurts")
        element("pain-5").tap()
        element("saveInjury").tap()
        XCTAssertTrue(text(containing: "Train around it").waitForExistence(timeout: 15))
        screenshot("21-injuries")

        tapScrolling("findCause")
        XCTAssertTrue(element("noDangerSigns").waitForExistence(timeout: 15))
        element("noDangerSigns").tap()
        for title in ["Point with one finger", "Slow one-leg squat", "During sport", "Ten small hops"] {
            XCTAssertTrue(text(containing: title).waitForExistence(timeout: 15), title)
            element("answer-0").tap()
        }
        XCTAssertTrue(text(containing: "jumper's knee").waitForExistence(timeout: 15))
        screenshot("21b-body-check")
        for _ in 0..<4 where !element("saveCheck").isHittable { app.swipeUp() }
        element("saveCheck").tap()
        XCTAssertTrue(waitForGone(element("saveCheck")))
        element("back").tap()

        tapScrolling("trainingSetup")
        XCTAssertTrue(element("chip-Lower abs").waitForExistence(timeout: 15))
        element("chip-Lower abs").tap()
        screenshot("21c-made-for-you")
    }
}
