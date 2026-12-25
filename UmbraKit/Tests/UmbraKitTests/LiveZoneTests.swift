import XCTest
@testable import UmbraKit

final class LiveZoneTests: XCTestCase {
    func testZonesFollowShareOfMax() {
        XCTAssertEqual(LiveZone.zone(bpm: 50, maxHeartRate: 200), 0)
        XCTAssertEqual(LiveZone.zone(bpm: 100, maxHeartRate: 200), 1)
        XCTAssertEqual(LiveZone.zone(bpm: 125, maxHeartRate: 200), 2)
        XCTAssertEqual(LiveZone.zone(bpm: 150, maxHeartRate: 200), 3)
        XCTAssertEqual(LiveZone.zone(bpm: 170, maxHeartRate: 200), 4)
        XCTAssertEqual(LiveZone.zone(bpm: 185, maxHeartRate: 200), 5)
        XCTAssertEqual(LiveZone.zone(bpm: 230, maxHeartRate: 200), 5)
        XCTAssertEqual(LiveZone.zone(bpm: 120, maxHeartRate: 0), 0)
    }

    /// Exactly 60% or 70% of max used to show one zone too low here, while the day's zones had it right.
    func testTheEdgesAreTheSameAsInTheDaysZones() {
        XCTAssertEqual(LiveZone.zone(bpm: 120, maxHeartRate: 200), 2)
        XCTAssertEqual(LiveZone.zone(bpm: 140, maxHeartRate: 200), 3)
        for bpm in 1...230 {
            let day = HeartZones.minutes(heartRates: [Double(bpm)], maxHeartRate: 200).firstIndex(of: 1).map { $0 + 1 } ?? 0
            XCTAssertEqual(LiveZone.zone(bpm: Double(bpm), maxHeartRate: 200), day, "\(bpm) bpm")
        }
    }

    func testRMSSDOfAlternatingGaps() {
        // Gaps alternate 1000 / 1050: every difference is 50 ms, so RMSSD is 50.
        let gaps = (0..<30).map { $0.isMultiple(of: 2) ? 1000.0 : 1050.0 }
        XCTAssertEqual(LiveZone.rmssd(gaps) ?? 0, 50, accuracy: 0.001)
    }

    func testRMSSDSkipsArtefactsAndNeedsEnoughBeats() {
        XCTAssertNil(LiveZone.rmssd([1000, 1010, 990]))
        var gaps = (0..<30).map { $0.isMultiple(of: 2) ? 1000.0 : 1020.0 }
        gaps.insert(2500, at: 10)   // out of range: dropped
        gaps.insert(400, at: 20)    // big jump: its pairs are skipped
        XCTAssertEqual(LiveZone.rmssd(gaps) ?? 0, 20, accuracy: 0.001)
    }
}
