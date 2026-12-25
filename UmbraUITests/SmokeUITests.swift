import XCTest

/// The one walk that runs before every release: Umbra starts, and every tab and main page opens.
/// The other walks go deeper and run at night, so an update doesn't have to wait an hour for them.
final class SmokeUITests: UmbraUITestCase {
    func testEveryTabOpens() throws {
        let onScreen = try identifiersOnScreen()
        for id in ["profileButton", "bandButton", "ring-SLEEP", "ring-RECOVERY", "ring-STRAIN", "stressMonitorTile"] {
            XCTAssertTrue(onScreen.contains(id), id)
        }
        open("ring-SLEEP", expect: "sleepStages")
        close("closeDetail")

        open("tab-health", expect: "heartRateCard")
        open("tab-training", expect: "trainingHeadline")
        open("tab-kitchen", expect: "recipe-Crispy Chicken Rice Bowl")
        open("coachBubble", expect: "companionInput")
        XCTAssertTrue(closeCoach())

        open("tab-home", expect: "dayTitleButton")
        open("profileButton", expect: "closeProfile")
        XCTAssertTrue(waitForGone(element("tab-home")), "The tab bar makes room for a page")
        close("closeProfile")
        XCTAssertTrue(appears(element("tab-home")), "and comes back")
    }
}
