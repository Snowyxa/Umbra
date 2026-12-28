import XCTest
@testable import UmbraKit

final class CoachModelTests: XCTestCase {
    func testKeepsWhatWasPicked() {
        XCTAssertEqual(CoachModel.saved("standard", hasModel: true), .light)
        XCTAssertEqual(CoachModel.saved("mini", hasModel: true), .mini)
    }

    func testNothingPicked() {
        // New install: Standard. An older version with a model and no saved choice had the light one.
        XCTAssertEqual(CoachModel.saved(nil, hasModel: false), .mini)
        XCTAssertEqual(CoachModel.saved(nil, hasModel: true), .light)
    }

    func testWhoHadLargeGetsStandard() {
        // Never Light, although they have a model: that's the trap of an unknown saved word.
        XCTAssertEqual(CoachModel.saved("smarter", hasModel: true), .mini)
        XCTAssertEqual(CoachModel.saved("smarter", hasModel: false), .mini)
        XCTAssertTrue(CoachModel.wasRemoved("smarter"))
        XCTAssertFalse(CoachModel.wasRemoved("standard"))
        XCTAssertFalse(CoachModel.wasRemoved(nil))
    }

    func testLargeDownloadIsDeleted() {
        XCTAssertTrue(CoachModel.isUnused(folder: "models--mlx-community--Qwen3-4B-4bit"))
        XCTAssertTrue(CoachModel.isUnused(folder: "models--mlx-community--Qwen3.5-4B-4bit"))
        for model in CoachModel.allCases { XCTAssertFalse(CoachModel.isUnused(folder: model.folderName), model.title) }
        // Only downloads: the training file and HubCache's own folders stay.
        XCTAssertFalse(CoachModel.isUnused(folder: "coach-1.safetensors"))
        XCTAssertFalse(CoachModel.isUnused(folder: ".locks"))
    }
}
