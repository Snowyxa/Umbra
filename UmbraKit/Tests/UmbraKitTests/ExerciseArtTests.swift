import XCTest
@testable import UmbraKit

final class ExerciseArtTests: XCTestCase {
    private var exercises: Set<String> { Set(TrainingLibrary.movements.map(\.id) + LiftLibrary.all.map(\.id)) }

    /// Where the app keeps the pictures, next to this package.
    private var pictures: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("Umbra/Resources/Moves")
    }

    private func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: pictures.appendingPathComponent(name).path)
    }

    func testEveryDrawingBelongsToAnExerciseAndHasBothPoses() {
        for (id, number) in ExerciseArt.drawings {
            XCTAssertTrue(exercises.contains(id), "\(id) isn't an exercise")
            for pose in 1...2 { XCTAssertTrue(exists("move-\(number)-\(pose).png"), "\(id): pose \(pose) is missing") }
        }
    }

    /// Without a drawing the muscle map is shown, so there has to be something to light up.
    func testEverythingElseHasMusclesToShow() {
        for movement in TrainingLibrary.movements { XCTAssertFalse(movement.areas.isEmpty, movement.id) }
        for lift in LiftLibrary.all { XCTAssertFalse(lift.areas.isEmpty, lift.id) }
        for stretch in StretchLibrary.all { XCTAssertFalse(stretch.areas.isEmpty, stretch.id) }
    }

    func testEveryBodyPartIsOnTheMap() {
        XCTAssertTrue(exists("body-front.png") && exists("body-back.png"))
        for area in BodyArea.allCases {
            XCTAssertTrue(exists("body-front-\(area.rawValue).png") || exists("body-back-\(area.rawValue).png"), area.rawValue)
        }
    }

    func testAGuideNeedsSomethingToShow() {
        XCTAssertTrue(ExerciseArt.hasGuide("bench-press"))
        XCTAssertTrue(ExerciseArt.hasGuide("russian-twist"), "No drawing, but a text")
        XCTAssertFalse(ExerciseArt.hasGuide("chest-press"))
        for id in ExerciseArt.lifts.keys { XCTAssertNotNil(LiftLibrary.lift(id), id) }
    }
}
