import XCTest
@testable import UmbraKit

final class MovingPicturesTests: XCTestCase {
    func testEveryMovingPictureHasAFigureAndAText() {
        for id in MovingPictures.ids {
            XCTAssertNotNil(Figure.named(id), id)
            XCTAssertFalse(MovingPictures.how(id).map(\.isEmpty) ?? true, id)
        }
        for id in MovingPictures.lifts.keys { XCTAssertNotNil(LiftLibrary.lift(id), id) }
    }

    func testBasicsStayStill() {
        for id in ["pull-up", "chin-up", "muscle-up", "push-up", "dip", "bench-press", "squat", "biceps-curl", "lat-pulldown"] {
            XCTAssertFalse(MovingPictures.has(id), id)
            XCTAssertNil(MovingPictures.how(id), id)
        }
    }

    func testEveryCoreLiftMoves() {
        for lift in LiftLibrary.all where lift.main == .core { XCTAssertTrue(MovingPictures.has(lift.id), lift.id) }
    }
}
