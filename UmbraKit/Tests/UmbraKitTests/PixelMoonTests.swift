import XCTest
@testable import UmbraKit

final class PixelMoonTests: XCTestCase {
    private func litCount(_ light: Double) -> Int {
        PixelMoon.squares(light: light, sign: .play).reduce(0) { sum, part in
            switch part.key {
            case .lit, .signOnLight: return sum + part.value.count
            default: return sum
            }
        }
    }

    func testIsRound() {
        XCTAssertNil(PixelMoon.shade(x: 0, y: 0, light: 1, sign: .play))
        XCTAssertNil(PixelMoon.shade(x: 55, y: 55, light: 1, sign: .play))
        XCTAssertNotNil(PixelMoon.shade(x: 28, y: 0, light: 1, sign: .play))
    }

    func testFillsUpFromTheRight() {
        XCTAssertEqual(litCount(0), 0)
        var before = 0
        for step in 1...10 {
            let now = litCount(Double(step) / 10)
            XCTAssertGreaterThan(now, before)
            before = now
        }
        let all = PixelMoon.squares(light: 1, sign: .play).values.reduce(0) { $0 + $1.count }
        XCTAssertEqual(before, all, "A full moon has no shadow")
        guard case .lit? = PixelMoon.shade(x: 50, y: 28, light: 0.3, sign: .play) else { return XCTFail("The right side is lit first") }
        guard case .darkEdge? = PixelMoon.shade(x: 0, y: 28, light: 0.3, sign: .play) else { return XCTFail("The left side is still dark") }
    }

    func testScoreGivesLight() {
        XCTAssertGreaterThan(litCount(PixelMoon.light(score: 0)), 0, "Never fully dark")
        XCTAssertEqual(PixelMoon.light(score: 100), 1)
        XCTAssertEqual(PixelMoon.light(score: 250), 1)
    }

    func testTheSignStaysReadable() {
        XCTAssertEqual(PixelMoon.shade(x: 25, y: 28, light: 1, sign: .play), .signOnLight)
        XCTAssertEqual(PixelMoon.shade(x: 25, y: 28, light: 0.1, sign: .play), .signOnDark)
        XCTAssertEqual(PixelMoon.shade(x: 35, y: 22, light: 1, sign: .tick), .signOnLight)
    }
}
