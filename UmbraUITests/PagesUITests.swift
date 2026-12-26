import UmbraKit
import XCTest

/// The pages behind Home: details, Health and Training.
final class PagesUITests: UmbraUITestCase {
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
        XCTAssertTrue(appears(text(containing: "HEART RATE ZONES")))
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
        XCTAssertTrue(appears(element("trendRange")))
        app.buttons["6 months"].firstMatch.tap()
        swipeUp(to: element("shareReport"))
        XCTAssertTrue(element("shareReport").label.contains("6 months"))
        screenshot("09c-trends")
        close("closeDetail")

        tapScrolling("vo2max", expect: "vo2Value")
        screenshot("16g-vo2-max")
        open("back", expect: "vo2max")

        // Weight over time, and logging a new weigh-in.
        tapScrolling("bodyCard")
        XCTAssertTrue(appears(element("bodyChart")))
        screenshot("19-body")
        open("logWeight", expect: "saveWeight")
        element("saveWeight").tap()
        XCTAssertTrue(waitForGone(element("saveWeight")), "Saved")
        close("closeBody")
    }

    func testTrainingTab() {
        open("tab-training", expect: "trainingHeadline")
        screenshot("16-training-top")

        // A gym session that's on your day: Training asks what you trained, and counts the days from there.
        XCTAssertFalse(element("logWorkout").exists, "Workouts log themselves")
        open("tab-home", expect: "addActivityButton")
        tapScrolling("addActivityButton")
        open("selectActivity", expect: "kindSearch")
        screenshot("16b-activities")
        element("kindSearch").tap()
        element("kindSearch").typeText("weightl")
        open("kind-weightlifting", expect: "chip-Chest")
        element("saveActivity").tap()
        open("tab-training", expect: "workoutQuestion")
        tapScrolling("chip-Chest", expect: "saveFocus")
        screenshot("16e-what-did-you-train")
        tapScrolling("saveFocus")
        swipeUp(to: element("last-chest"))
        XCTAssertTrue(element("last-chest").label.contains("today"), element("last-chest").label)
        screenshot("16g-last-trained")
        XCTAssertTrue(element("logged-weightlifting").exists, "The workout is in this week's list")

        // Weights: pick an exercise, save a set, and see it counted for the muscle.
        tapScrolling("weights", expect: "addLift")
        open("addLift", expect: "lift-bench-press")
        element("lift-bench-press").tap()
        XCTAssertTrue(appears(element("saveSet-bench-press")))
        element("more-kg-bench-press").tap()
        open("saveSet-bench-press", expect: "sets-bench-press")
        XCTAssertEqual(element("sets-bench-press").label, "2.5 kg × 8")
        XCTAssertTrue(appears(element("load-chest")))
        screenshot("16h-weights")
        open("back", expect: "weights")

        // A goal shows how far you are.
        tapScrolling("weeklyGoals", expect: "goalToggle-workouts")
        app.switches["goalToggle-workouts"].firstMatch.tap()
        XCTAssertTrue(appears(element("goalTarget-workouts")))
        open("goalsDone", expect: "weights")
        screenshot("16i-goals")

        // The week opens the logbook.
        tapScrolling("logbook", expect: "back")
        element("tab-training").tap()
        XCTAssertTrue(waitForGone(element("back")), "Tapping the tab you're on goes back to its start")
        XCTAssertTrue(appears(element("trainingHeadline")))

        // A gym workout is one tap away, with its first exercise shown.
        tapScrolling("workout-full-athletic", expect: "finishWorkout")
        screenshot("16d-gym-workout")
        open("back", expect: "trainingHeadline")

        // Swipe to Stretching and back, or tap its name.
        app.swipeLeft()
        XCTAssertTrue(appears(element("dailyBend")), "Swiping opens Stretching")
        XCTAssertTrue(element("section-stretching").isSelected)
        app.swipeRight()
        XCTAssertTrue(appears(element("trainingHeadline")), "Swiping back opens Workouts")
        open("section-stretching", expect: "dailyBend")
        screenshot("16c-stretching")

        // A stretch routine plays step by step.
        let routine = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'routine-'")).firstMatch
        XCTAssertTrue(appears(routine))
        tapScrolling(routine.identifier)
        open("startRoutine", expect: "playerPhase")
        XCTAssertEqual(element("playerPhase").label, "GET READY")
        element("nextStretch").tap()
        screenshot("16f-stretch-player")
        close("closePlayer")
        XCTAssertTrue(appears(element("startRoutine")))
    }

    /// A wrong name draws nothing at all, so every activity's symbol is checked on a real iOS.
    func testEveryActivityHasAnIcon() {
        for kind in ActivitySummary.Kind.allCases {
            XCTAssertNotNil(UIImage(systemName: kind.symbol), "\(kind.title): \(kind.symbol)")
        }
    }

    /// Log a sore knee, find a likely cause, and see it back in the log.
    func testInjuryLogAndBodyCheck() {
        open("tab-training", expect: "section-injuries")
        element("section-injuries").tap()
        open("spot-kneeleft", expect: "saveInjury")
        XCTAssertFalse(element("saveInjury").isEnabled, "First say how much it hurts")
        element("pain-5").tap()
        element("saveInjury").tap()
        XCTAssertTrue(appears(text(containing: "Train around it")))
        screenshot("21-injuries")

        tapScrolling("findCause", expect: "noDangerSigns")
        element("noDangerSigns").tap()
        for title in ["Point with one finger", "Slow one-leg squat", "During sport", "Ten small hops"] {
            XCTAssertTrue(appears(text(containing: title)), title)
            element("answer-0").tap()
        }
        XCTAssertTrue(appears(text(containing: "jumper's knee")))
        screenshot("21b-body-check")
        swipeUp(to: element("saveCheck"))
        element("saveCheck").tap()
        XCTAssertTrue(waitForGone(element("saveCheck")))

        element("section-workouts").tap()
        tapScrolling("trainingSetup", expect: "chip-Lower abs")
        screenshot("21c-made-for-you")
    }
}
