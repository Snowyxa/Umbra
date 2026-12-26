import XCTest
@testable import UmbraKit

final class FigureTests: XCTestCase {
    private var lines: [Substring] { FigureLibrary.source.split(separator: "\n") }

    func testEveryExerciseAndStretchHasAFigure() {
        for movement in TrainingLibrary.movements { XCTAssertNotNil(Figure.named(movement.id), movement.id) }
        for stretch in StretchLibrary.all { XCTAssertNotNil(Figure.named(stretch.id), stretch.id) }
        for lift in LiftLibrary.all {
            XCTAssertNotNil(Figure.named(lift.id), lift.id)
            XCTAssertFalse(lift.areas.isEmpty, lift.id)
        }
    }

    func testEveryWorkoutHasItsOwnPicture() {
        let covers = TrainingLibrary.workouts.compactMap { $0.cover?.id }
        XCTAssertEqual(Set(covers).count, TrainingLibrary.workouts.count, "\(covers)")
    }

    func testEveryLineCanBeReadAndIsUsed() {
        let known = Set(TrainingLibrary.movements.map(\.id) + StretchLibrary.all.map(\.id) + LiftLibrary.all.map(\.id))
        for line in lines {
            let id = String(line.split(separator: " ")[0])
            XCTAssertTrue(known.contains(id), "\(id) isn't an exercise or stretch")
            if !line.contains(" = ") { XCTAssertNotNil(Figure.read(line: line), String(line)) }
        }
        XCTAssertEqual(FigureLibrary.figures.count, lines.count, "No name twice")
    }

    func testAMistakeIsNotReadSilently() {
        XCTAssertNil(Figure.read(line: "x side | | h0,.9 q1"))
        XCTAssertNil(Figure.read(line: "x side | sofa 1 2 | h0,.9"))
        XCTAssertNil(Figure.read(line: "x side | h0,.9"))
        XCTAssertNil(Figure.read(line: "x side | | h0"))
    }

    /// An elbow that flips to the other side, or a pose that forgets a joint, shows up as a jump.
    func testNothingJumps() {
        for (id, figure) in FigureLibrary.figures {
            let round = figure.duration(), count = Int(round * 120)
            var before = figure.joints(at: 0)
            for step in 1...count {
                let now = figure.joints(at: round * Double(step) / Double(count))
                for (a, b) in zip(points(before), points(now)) {
                    XCTAssertLessThan(hypot(a.x - b.x, a.y - b.y), 0.13, "\(id) at step \(step) of \(count)")
                }
                before = now
            }
        }
    }

    func testStaysOnTheFloorAndInThePicture() {
        for (id, figure) in FigureLibrary.figures {
            for step in 0..<40 {
                for point in points(figure.joints(at: figure.duration() * Double(step) / 40)) {
                    if !figure.isOnMat { XCTAssertGreaterThan(point.y, -0.03, "\(id) goes through the floor") }
                    XCTAssertTrue(point.x > figure.left - 0.05 && point.x < figure.left + figure.size + 0.05, "\(id) leaves the picture")
                    XCTAssertTrue(point.y > figure.bottom - 0.05 && point.y < figure.bottom + figure.size + 0.05, "\(id) leaves the picture")
                }
            }
        }
    }

    func testHoldKeepsTheLastPose() throws {
        let figure = try XCTUnwrap(Figure.named("hip-flexor"))
        XCTAssertEqual(figure.duration(hold: 3) - figure.duration(hold: 0), 3, accuracy: 0.001)
        XCTAssertEqual(figure.joints(at: 1.4 + 1.5, hold: 3).hips.x, figure.still.hips.x, accuracy: 0.001)
        XCTAssertNotEqual(figure.joints(at: 0).hips.x, figure.still.hips.x)
    }

    func testStrangeTimesAreSafe() throws {
        let figure = try XCTUnwrap(Figure.named("push-up"))
        XCTAssertEqual(figure.joints(at: .nan), figure.joints(at: 0))
        XCTAssertEqual(figure.joints(at: -1).hips.y, figure.joints(at: figure.duration() - 1).hips.y, accuracy: 0.001)
    }

    private func points(_ joints: Figure.Joints) -> [Figure.Point] {
        [joints.nearArm, joints.farArm, joints.nearLeg, joints.farLeg].flatMap { [$0.root, $0.joint, $0.end] }
            + [joints.nearToe, joints.farToe, joints.hips, joints.back, joints.shoulders, joints.head]
    }
}
