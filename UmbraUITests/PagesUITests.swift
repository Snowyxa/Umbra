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
        open("tab-health", expect: "umbraAge")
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
        XCTAssertTrue(waitForGone(element("saveFocus")))
        // The made-up days can have gym sessions too, so look for this one.
        // The newest day is on top; tapping it opens its workouts.
        let day = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'trainedDay-'")).firstMatch
        XCTAssertTrue(appears(day))
        tapScrolling(day.identifier, expect: "editWorkout")
        let marked = NSPredicate(format: "identifier == 'trainedFocus' AND label CONTAINS 'Chest'")
        XCTAssertTrue(appears(app.descendants(matching: .any).matching(marked).firstMatch), "The day says what you trained")
        screenshot("16k-trained-day")
        open("back", expect: "trainingHeadline")

        // Start shows the first exercise with its picture. A set is one tap, Next goes on.
        open("tab-training", expect: "gymDay-back")
        tapScrolling("gymDay-back")
        XCTAssertTrue(holds("label CONTAINS 'Back'", for: element("trainingHeadline")))
        tapScrolling("startGym", expect: "saveSet-lat-pulldown")
        element("more-kg-lat-pulldown").tap()
        open("saveSet-lat-pulldown", expect: "sets-lat-pulldown")
        XCTAssertEqual(element("sets-lat-pulldown").label, "2.5 kg × 8")
        XCTAssertTrue(element("show-lat-pulldown").exists, "A drawing opens to show both poses")
        screenshot("16h-gym-step")
        open("nextLift", expect: "saveSet-cable-row")

        // The list: take one out, add one, and go to it. Finish puts the session on your day.
        open("gymList", expect: "addLift")
        element("remove-cable-row").tap()
        XCTAssertTrue(waitForGone(element("remove-cable-row")))
        open("addLift", expect: "liftSearch")
        element("liftSearch").tap()
        element("liftSearch").typeText("wood")
        open("lift-wood-chop", expect: "step-wood-chop")
        screenshot("16i-gym-list")
        open("step-wood-chop", expect: "saveSet-wood-chop")
        // No drawing for this one: the muscle map opens with how it goes.
        open("show-wood-chop", expect: "closeGuide")
        screenshot("16j-gym-guide")
        close("closeGuide")
        open("finishGym", expect: "startGym")
        XCTAssertTrue(waitForGone(element("finishGym")))

        // Your list is still there the next time.
        tapScrolling("changeGym", expect: "remove-wood-chop")
        XCTAssertFalse(element("remove-cable-row").exists, "Taken out stays out")
        close("closeGymList")

        // The plus puts a ready-made workout next to your gym days.
        tapScrolling("gymDay-add", expect: "addWorkout-tennis-power")
        element("addWorkout-tennis-power").tap()
        screenshot("16l-add-workout")
        close("closeAddWorkout")
        tapScrolling("gymDay-tennis-power", expect: "startWorkout")
        screenshot("16m-added-workout")
        tapScrolling("removeWorkout")
        XCTAssertTrue(waitForGone(element("removeWorkout")))

        // The week opens the logbook.
        tapScrolling("logbook", expect: "back")
        element("tab-training").tap()
        XCTAssertTrue(waitForGone(element("back")), "Tapping the tab you're on goes back to its start")
        XCTAssertTrue(appears(element("trainingHeadline")))

        // A gym workout is one tap away.
        tapScrolling("workout-recovery", expect: "finishWorkout")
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
