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

    func testFliesAroundTheLogoNotBehindIt() {
        for seed: UInt64 in [1, 7, 19] {
            let flight = makeFlight(seed: seed)
            for pose in frames(flight) {
                // The bob can dip it a few points; it never goes behind the logo.
                XCTAssertGreaterThan(hypot(pose.position.x - 171, pose.position.y - 107), flight.keepOut - 7)
            }
        }
    }

    func testHasVariety() {
        let poses = frames(makeFlight(seed: 9))
        XCTAssertTrue(poses.contains { $0.scale > 1.05 }, "stretches on hops")
        XCTAssertTrue(poses.contains { $0.facingLeft } && poses.contains { !$0.facingLeft }, "turns both ways")
    }

    func testSpinsSometimes() {
        let spinning = frames(makeFlight()).contains { abs($0.angle) > 90 }
        XCTAssertTrue(spinning)
    }

    func testKeepsMovingBetweenHovers() {
        let poses = frames(makeFlight(seed: 11))
        var distance = 0.0
        for (a, b) in zip(poses, poses.dropFirst()) {
            distance += hypot(b.position.x - a.position.x, b.position.y - a.position.y)
        }
        XCTAssertGreaterThan(distance / 600, 20, "average speed in pt/s")
        XCTAssertLessThan(distance / 600, 75, "calmer: moves less than before")
    }

    func testHoversOnTheSpotToTalk() {
        let poses = frames(makeFlight(seed: 5))
        let hovering = poses.filter { $0.hoverNumber != nil }
        XCTAssertGreaterThan(hovering.count, 60 * 30, "Stops to talk for at least 30 s in 10 min")
        // While hovering it only floats up and down a little.
        let first = try! XCTUnwrap(hovering.first?.hoverNumber)
        let one = poses.filter { $0.hoverNumber == first }
        let xs = one.map(\.position.x), ys = one.map(\.position.y)
        XCTAssertLessThan(xs.max()! - xs.min()!, 0.5)
        XCTAssertLessThan(ys.max()! - ys.min()!, 8.5)
        XCTAssertGreaterThan(one.count, Int(2.7 * 60), "Long enough to read a line")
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
