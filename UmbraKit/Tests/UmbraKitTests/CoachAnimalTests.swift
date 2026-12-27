import XCTest
@testable import UmbraKit

final class CoachAnimalTests: XCTestCase {
    func testStartsAsTheIceCatAndIsRemembered() throws {
        for old in ["{}", #"{"coachAnimal":"dragon"}"#] {
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8)).coachAnimal, .ice)
        }
        var settings = AppSettings()
        settings.coachAnimal = .polarBear
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testNames() {
        XCTAssertEqual(CoachAnimal.polarBear.title, "Polar bear")
        XCTAssertEqual(CoachAnimal.ginger.spokenName, "Ginger cat")
        XCTAssertEqual(CoachAnimal.panda.spokenName, "Panda")
        XCTAssertFalse(CoachAnimal.panda.words.contains("Meow!"))
    }

    func testBackdropIsRememberedAndNeverBreaksTheSettings() throws {
        for old in ["{}", #"{"coachBackdrop":"scene:volcano"}"#, #"{"coachBackdrop":"color:xyz"}"#, #"{"coachBackdrop":7}"#] {
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8)).coachBackdrop, .own, old)
        }
        for backdrop in CoachBackdrop.choices + [.color(0), .color(0x1A2B3C), .color(0xFFFFFF)] {
            var settings = AppSettings()
            settings.coachBackdrop = backdrop
            XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)), settings)
        }
        XCTAssertEqual(CoachBackdrop.color(0x00000A).word, "color:00000A")
    }

    func testBackdropPictures() {
        XCTAssertEqual(CoachBackdrop.own.file(for: .panda), "panda-scene.png")
        XCTAssertNil(CoachBackdrop.theme.file(for: .panda))
        let folder = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../Umbra/Resources/Companions").standardizedFileURL
        for scene in CoachBackdrop.Scene.allCases {
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(scene.file).path), scene.file)
        }
    }

    /// The app shows nothing when a sheet is missing, so check that every animal has all of them.
    func testEveryAnimalHasAllItsDrawings() {
        let folder = URL(fileURLWithPath: #filePath).appendingPathComponent("../../../../Umbra/Resources/Companions").standardizedFileURL
        for animal in CoachAnimal.allCases {
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(animal.sceneFile).path), "\(animal) has no scene")
            for sheet in CoachAnimal.Sheet.allCases {
                let file = folder.appendingPathComponent(animal.file(sheet)).path
                XCTAssertTrue(FileManager.default.fileExists(atPath: file), animal.file(sheet))
            }
        }
    }
}
