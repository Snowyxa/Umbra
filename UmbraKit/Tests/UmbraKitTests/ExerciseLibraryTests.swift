import XCTest
@testable import UmbraKit

final class ExerciseLibraryTests: XCTestCase {
    func testFindsRehabForAches() throws {
        let knee = try XCTUnwrap(ExerciseLibrary.plan(for: "my knee hurts after tennis"))
        XCTAssertTrue(knee.isRehab)
        XCTAssertTrue(knee.text.contains("Wall sit"))
        XCTAssertTrue(knee.text.contains("physio"), "Rehab always says when to get help")
        XCTAssertEqual(ExerciseLibrary.plan(for: "tennis elbow")?.title, "Easy elbow exercises (tennis elbow)")
        XCTAssertEqual(ExerciseLibrary.plan(for: "lower back pain")?.title, "Easy lower-back exercises")
    }

    func testFindsSessionsForGoals() {
        XCTAssertEqual(ExerciseLibrary.plan(for: "leg day")?.isRehab, false)
        XCTAssertEqual(ExerciseLibrary.plan(for: "something for tennis footwork")?.title, "Tennis conditioning (30 min)")
        XCTAssertEqual(ExerciseLibrary.plan(for: "I'm sore and tired")?.title, "Recovery day (20–30 min)")
        XCTAssertNil(ExerciseLibrary.plan(for: "pizza"))
    }
}
