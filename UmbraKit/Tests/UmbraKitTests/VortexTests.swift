import XCTest
@testable import UmbraKit

final class VortexTests: XCTestCase {
    private func result(_ age: Double, real: Double = 23) -> UmbraAge.Result {
        .init(age: age, chronologicalAge: real, factors: [], nights: 40)
    }
    private func look(_ age: Double? = nil, nights: Int = 10) -> AgeLook {
        AgeLook(result: age.map { result($0) }, calibration: Calibration(nightsRecorded: nights, nightsNeeded: 21))
    }
    private func frame(_ style: VortexStyle, _ look: AgeLook, time: TimeInterval = 100, tilt: Double = 60) -> VortexFrame {
        Vortex.frame(style, width: 330, height: 300, time: time, tilt: tilt * .pi / 180, look: look, formed: look.formed())
    }

    func testAFrameTakesFewStrokesOfPaint() {
        for style in VortexStyle.allCases {
            for look in [look(), look(20)] {
                let used = frame(style, look).layers.filter { !$0.dots.isEmpty }
                XCTAssertFalse(used.isEmpty)
                XCTAssertLessThanOrEqual(used.count, VortexFrame.levels * 3)
                XCTAssertEqual(used.map(\.opacity), used.map(\.opacity).sorted(), "Dim first")
            }
        }
    }

    func testEverythingStaysInsideThePicture() {
        for style in VortexStyle.allCases {
            for look in [look(nil, nights: 0), look(), look(20), look(80)] {
                for tilt in [40.0, 60, 80] {
                    for time in stride(from: 0.0, to: 60, by: 7) {
                        for layer in frame(style, look, time: time, tilt: tilt).layers {
                            XCTAssertTrue(layer.dots.allSatisfy { (-2...332).contains($0.x) && (-2...302).contains($0.y) }, "\(style) \(tilt)")
                        }
                    }
                }
            }
        }
    }

    func testVerdict() {
        XCTAssertEqual(look().verdict, .calibrating)
        XCTAssertEqual(look(20).verdict, .younger)
        XCTAssertEqual(look(23.04).verdict, .same)
        XCTAssertEqual(look(25).verdict, .older)
    }

    func testItComesTogetherNightByNightAndThenChanges() {
        XCTAssertEqual(look(nil, nights: 0).formed(), 0)
        XCTAssertLessThan(look(nil, nights: 5).formed(), look(nil, nights: 20).formed())
        XCTAssertEqual(look(nil, nights: 21).formed(), 0.4, accuracy: 0.001)
        let known = look(20, nights: 21)
        XCTAssertEqual(known.formed(sinceReveal: 0), 0.4, accuracy: 0.001, "Starts where learning stopped")
        XCTAssertGreaterThan(known.formed(sinceReveal: 2), known.formed(sinceReveal: 1))
        XCTAssertEqual(known.formed(sinceReveal: 3), 1)
        XCTAssertEqual(known.formed(), 1)
    }

    func testNewDesignsLookDifferentOnceTheAgeIsKnown() {
        for style in VortexStyle.allCases where style.changesWithAge {
            XCTAssertNotEqual(frame(style, look()).layers, frame(style, look(20)).layers, "\(style)")
        }
    }

    func testTheColours() {
        func tones(_ style: VortexStyle) -> Set<VortexFrame.Tone> { Set(frame(style, look(20)).layers.filter { !$0.dots.isEmpty }.map(\.tone)) }
        for style in [VortexStyle.galaxy, .stellarator, .orb] { XCTAssertEqual(tones(style), Set(VortexFrame.Tone.allCases), "\(style)") }
        XCTAssertEqual(tones(.orbits), [.main, .bright], "All orbits have one colour")
    }

    func testNothingBehindTheWords() {
        for style in VortexStyle.allCases {
            for look in [look(), look(20)] {
                for tilt in [40.0, 60, 80] {
                    for time in stride(from: 0.0, to: 40, by: 3) {
                        for dot in frame(style, look, time: time, tilt: tilt).layers.flatMap(\.dots) {
                            let x = abs(dot.x - 165), y = abs(dot.y - 150)
                            // "Calculating" is the widest line, the number with its two small lines the highest part.
                            XCTAssertFalse((x < 76 && y < 16) || (x < 54 && y < 34), "\(style) \(tilt)")
                        }
                    }
                }
            }
        }
    }

    func testDotsMoveSmoothly() {
        // In 1/60 s nothing may jump: the same amount of light, almost.
        for style in VortexStyle.allCases {
            func light(_ time: TimeInterval) -> Double { frame(style, look(20), time: time).layers.reduce(0) { $0 + $1.opacity * Double($1.dots.count) } }
            for step in 0..<120 {
                let a = light(50 + Double(step) / 60), b = light(50 + Double(step + 1) / 60)
                XCTAssertEqual(a, b, accuracy: a * 0.02, "\(style)")
            }
        }
    }

    func testEnoughDotsToSeeTheShapeAndFewEnoughToStayLight() {
        for style in VortexStyle.allCases {
            let dots = frame(style, look(20)).layers.reduce(0) { $0 + $1.dots.count }
            XCTAssertTrue((600...1300).contains(dots), "\(style) has \(dots)")
        }
    }

    func testEveryNightAddsLight() {
        func light(_ style: VortexStyle, _ nights: Int) -> Double {
            frame(style, look(nil, nights: nights)).layers.reduce(0) { $0 + $1.opacity * Double($1.dots.count) }
        }
        for style in [VortexStyle.orbits] {
            XCTAssertLessThan(light(style, 2), light(style, 11), "\(style)")
            XCTAssertLessThan(light(style, 11), light(style, 20), "\(style)")
        }
    }

    func testEverythingMoves() {
        for style in VortexStyle.allCases {
            XCTAssertNotEqual(frame(style, look(20), time: 10).layers, frame(style, look(20), time: 10.5).layers, "\(style)")
        }
    }

    func testAnUnknownStyleKeepsTheOtherSettings() throws {
        let saved = #"{"vortexStyle":"comet","alarmHour":6}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(saved.utf8))
        XCTAssertEqual(settings.vortexStyle, .galaxy)
        XCTAssertEqual(settings.alarmHour, 6)
    }
}
