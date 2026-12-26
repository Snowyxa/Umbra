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
                let used = frame(style, look).layers.filter { !$0.dots.isEmpty || !$0.lines.isEmpty }
                XCTAssertFalse(used.isEmpty)
                XCTAssertLessThanOrEqual(used.count, VortexFrame.levels * 2)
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
                            let points = layer.dots.map { ($0.x, $0.y) } + layer.lines.flatMap { $0.points.map { ($0.x, $0.y) } }
                            XCTAssertTrue(points.allSatisfy { (-2...332).contains($0.0) && (-2...302).contains($0.1) }, "\(style) \(tilt)")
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
        for style in [VortexStyle.orb, .rings] {
            XCTAssertNotEqual(frame(style, look()).layers, frame(style, look(20)).layers)
        }
    }

    func testARingForEveryNightThenForEveryYear() {
        func lines(_ look: AgeLook) -> Int { frame(.rings, look).layers.reduce(0) { $0 + $1.lines.count } }
        XCTAssertEqual(lines(look()), 21)
        XCTAssertEqual(lines(look(22.6)), 23)
        XCTAssertEqual(lines(look(45)), 23, "Two years a ring")
    }

    func testAnUnknownStyleKeepsTheOtherSettings() throws {
        let saved = #"{"vortexStyle":"comet","alarmHour":6}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(saved.utf8))
        XCTAssertEqual(settings.vortexStyle, .galaxy)
        XCTAssertEqual(settings.alarmHour, 6)
    }
}
