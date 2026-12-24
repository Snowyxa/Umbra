import XCTest
@testable import UmbraKit

final class CatFlightTests: XCTestCase {
    private let width = 345.0, height = 286.0, logoWidth = 150.0, logoHeight = 176.0

    private func makeFlight(seed: UInt64 = 7) -> CatFlight {
        CatFlight(width: width, height: height, logoWidth: logoWidth, logoHeight: logoHeight, seed: seed)
    }

    /// Five minutes of flight, 60 frames a second.
    private func frames(_ flight: CatFlight) -> [CatFlight.Pose] {
        (0..<(60 * 300)).map { flight.pose(at: Double($0) / 60) }
    }

    func testStaysInsideTheAreaAndOutOfTheLogo() {
        for seed: UInt64 in [1, 7, 19] {
            for pose in frames(makeFlight(seed: seed)) {
                let x = abs(pose.position.x - width / 2), y = abs(pose.position.y - height / 2)
                XCTAssert(x <= width / 2 - 20 && y <= height / 2 - 20, "leaves the area at \(pose.position)")
                XCTAssert(x >= logoWidth / 2 + 18 || y >= logoHeight / 2 + 18, "touches the logo at \(pose.position)")
            }
        }
    }

    func testMovesAndTurnsSmoothly() {
        for seed: UInt64 in [3, 11] {
            let poses = frames(makeFlight(seed: seed))
            for (a, b) in zip(poses, poses.dropFirst()) {
                XCTAssertLessThan(hypot(b.position.x - a.position.x, b.position.y - a.position.y), 3.5, "jumped")
                XCTAssertLessThan(abs(b.turn - a.turn), 0.25, "snapped round")
                // Whole turns look the same, so a finished flip may start again from zero.
                let swing = (b.angle - a.angle).remainder(dividingBy: 360)
                XCTAssertLessThan(abs(swing), 15, "snapped to another angle")
            }
        }
    }

    func testGoesAllTheWayRound() {
        let poses = frames(makeFlight(seed: 5))
        XCTAssertTrue(poses.contains { $0.position.y < height / 2 - logoHeight / 2 }, "above the logo")
        XCTAssertTrue(poses.contains { $0.position.y > height / 2 + logoHeight / 2 }, "under the name")
        XCTAssertTrue(poses.contains { $0.turn > 0.9 } && poses.contains { $0.turn < -0.9 }, "looks both ways")
    }

    func testFlipsHeadOverHeelsBothWays() {
        let flips = frames(makeFlight()).filter { $0.move == .flip }
        XCTAssertTrue(flips.contains { $0.angle > 170 })
        XCTAssertTrue(flips.contains { $0.angle < -170 })
    }

    /// The words need room beside the logo, so she only stops there.
    func testTalksBesideTheLogo() {
        let poses = frames(makeFlight(seed: 9)).filter { $0.move == .hover }
        XCTAssertGreaterThan(poses.count, 60 * 20)
        for pose in poses {
            XCTAssertGreaterThan(abs(pose.position.x - width / 2), logoWidth / 2 + 25)
            XCTAssertLessThan(pose.position.y, height / 2)
            XCTAssertGreaterThan(pose.position.y, 66, "room for a word above her")
        }
        XCTAssertEqual(makeFlight().pose(at: 0).move, .hover, "starts with hello")
        XCTAssertEqual(makeFlight().pose(at: 0).stops, 0)
    }

    func testSameSeedSameFlight() {
        let a = makeFlight(seed: 42), b = makeFlight(seed: 42)
        let early = a.pose(at: 5)
        for second in stride(from: 0.0, to: 120, by: 0.37) { XCTAssertEqual(a.pose(at: second), b.pose(at: second)) }
        XCTAssertEqual(a.pose(at: 5), early, "an earlier moment stays the same")
    }

    func testTinyAreaDoesNotCrash() {
        _ = CatFlight(width: 10, height: 10, logoWidth: 4, logoHeight: 4, seed: 1).pose(at: 30)
        _ = CatFlight(width: 0, height: 0, logoWidth: 0, logoHeight: 0, seed: 1).pose(at: 30)
    }
}
