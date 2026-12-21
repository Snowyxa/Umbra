import XCTest
@testable import UmbraKit

final class AlarmTestTests: XCTestCase {
    let fireAt = TestSupport.date(2026, 12, 22, 10, 0, 10)

    func testPhases() {
        XCTAssertEqual(AlarmTest.phase(fireAt: nil, now: fireAt), .idle)
        XCTAssertEqual(AlarmTest.phase(fireAt: fireAt, now: fireAt.addingTimeInterval(-10)), .countdown(seconds: 10, progress: 0))
        XCTAssertEqual(AlarmTest.phase(fireAt: fireAt, now: fireAt.addingTimeInterval(-5)), .countdown(seconds: 5, progress: 0.5))
        XCTAssertEqual(AlarmTest.phase(fireAt: fireAt, now: fireAt), .buzzing)
        XCTAssertEqual(AlarmTest.phase(fireAt: fireAt, now: fireAt.addingTimeInterval(6)), .asking)
    }

    func testLevelsGoUp() {
        XCTAssertEqual(AlarmProtocol.Strength.allCases.map(\.level), [1, 2, 3, 4])
    }
}
