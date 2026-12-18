import XCTest
@testable import UmbraKit

final class ShadowFlightTests: XCTestCase {
    private func makeFlight(seed: UInt64 = 7) -> ShadowFlight {
        ShadowFlight(width: 342, height: 250, margin: 22,
                     logoCenter: .init(x: 171, y: 107), logoSize: 118, seed: seed)
    }

    /// Ten minutes of flight, 60 frames a second.
    private func frames(_ flight: ShadowFlight) -> [ShadowFlight.Pose] {
        (0..<(60 * 600)).map { flight.pose(at: Double($0) / 60) }
    }

    func testStaysInsideTheArea() {
        for pose in frames(makeFlight()) {
            XCTAssert((22...320).contains(pose.position.x), "x \(pose.position.x)")
            XCTAssert((22...228).contains(pose.position.y), "y \(pose.position.y)")
        }
    }

    func testMovesSmoothlyWithoutJumps() {
        let poses = frames(makeFlight(seed: 3))
        for (a, b) in zip(poses, poses.dropFirst()) {
            let step = hypot(b.position.x - a.position.x, b.position.y - a.position.y)
            XCTAssertLessThan(step, 9, "jumped \(step) pt in one frame")
        }
    }

    func testFliesThroughTheU() {
        let near = frames(makeFlight()).filter { hypot($0.position.x - 171, $0.position.y - 107) < 6 }
        XCTAssertFalse(near.isEmpty)
    }

    func testSpinsSometimes() {
        let spinning = frames(makeFlight()).contains { abs($0.angle) > 90 }
        XCTAssertTrue(spinning)
    }

    func testMovesFasterThanBefore() {
        // The old version took 2.5-5 s per hop with pauses; now it covers ground quickly.
        let poses = frames(makeFlight(seed: 11))
        var distance = 0.0
        for (a, b) in zip(poses, poses.dropFirst()) {
            distance += hypot(b.position.x - a.position.x, b.position.y - a.position.y)
        }
        XCTAssertGreaterThan(distance / 600, 60, "average speed in pt/s")
    }

    func testSameSeedSameFlight() {
        let a = makeFlight(seed: 42), b = makeFlight(seed: 42)
        for second in stride(from: 0.0, to: 120, by: 0.37) {
            XCTAssertEqual(a.pose(at: second), b.pose(at: second))
        }
    }

    func testAskingForAnEarlierMomentStillWorks() {
        let flight = makeFlight()
        let early = flight.pose(at: 5)
        _ = flight.pose(at: 300)
        XCTAssertEqual(flight.pose(at: 5), early)
    }

    func testTinyAreaDoesNotCrash() {
        let flight = ShadowFlight(width: 10, height: 10, logoCenter: .init(x: 5, y: 5), logoSize: 4, seed: 1)
        _ = flight.pose(at: 30)
    }
}
