import XCTest
@testable import UmbraKit

final class CoachTextTests: XCTestCase {
    func testSignsDisappearAndListsStayReadable() {
        XCTAssertEqual(CoachText.plain("Here's the update:\n\n- **Weightlifting**: 13:55–15:51\n* `Recovery`: 67%"),
                       "Here's the update:\n\n• Weightlifting: 13:55–15:51\n• Recovery: 67%")
        XCTAssertEqual(CoachText.plain("## Today\nRest."), "Today\nRest.")
    }

    func testHalfWrittenBoldNeverShows() {
        XCTAssertEqual(CoachText.plain("- **Strain*"), "• Strain")
        XCTAssertEqual(CoachText.plain("Good. **"), "Good. ")
    }

    func testOrdinaryTextStaysTheSame() {
        for text in ["Aim for 14-18.", "3 * 12 reps", "Band #2 is -1 °C", ""] {
            XCTAssertEqual(CoachText.plain(text), text)
        }
    }

    func testLongDraft() {
        XCTAssertFalse(CoachText.isLong("Set my alarm to 7:30"))
        XCTAssertTrue(CoachText.isLong("One\nTwo"))
        XCTAssertTrue(CoachText.isLong(String(repeating: "word ", count: 20)))
    }
}
