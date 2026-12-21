import XCTest
@testable import UmbraKit

final class StageBreakdownTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_798_000_000)

    func testPercentsAlwaysAddUpTo100() {
        XCTAssertEqual(TimeShare.percents([1, 1, 1]), [34, 33, 33])
        XCTAssertEqual(TimeShare.percents([30, 240, 90, 100]).reduce(0, +), 100)
        XCTAssertEqual(TimeShare.percents([0, 0]), [0, 0])
        XCTAssertEqual(TimeShare.percents([50, 50]), [50, 50])
    }

    func testSleepTableHasTheFourWhoopStages() throws {
        let sleep = SleepDetail(bedtime: start, wakeTime: start.addingTimeInterval(480 * 60), inBedMinutes: 480,
                                asleepMinutes: 440, latencyMinutes: 15, awakeMinutes: 25, disturbances: 3,
                                lightMinutes: 230, deepMinutes: 100, remMinutes: 110)
        let rows = try XCTUnwrap(SleepStageBreakdown.make(sleep))
        XCTAssertEqual(rows.map(\.title), ["Awake", "Light", "SWS (Deep)", "REM"])
        XCTAssertEqual(rows.map(\.minutes), [40, 230, 100, 110])
        XCTAssertEqual(rows.map(\.minutes).reduce(0, +), sleep.inBedMinutes)
        XCTAssertEqual(rows.map(\.percent), [8, 48, 21, 23])
        XCTAssertEqual(SleepStageBreakdown.restorativeMinutes(sleep), 210)
    }

    func testNoStagesNoTable() {
        let sleep = SleepDetail(bedtime: start, wakeTime: start, inBedMinutes: 60, asleepMinutes: 60,
                                latencyMinutes: 0, awakeMinutes: 0, disturbances: 0)
        XCTAssertNil(SleepStageBreakdown.make(sleep))
    }

    func testStressTimeByLevel() throws {
        let points = [0.4, 0.9, 1.5, 2.6].enumerated().map { StressPoint(minuteOfDay: 600 + $0.offset * 15, value: $0.element) }
        let rows = try XCTUnwrap(StressBreakdown.make(points))
        XCTAssertEqual(rows.map(\.title), ["Low", "Medium", "High"])
        XCTAssertEqual(rows.map(\.minutes), [30, 15, 15])
        XCTAssertEqual(rows.map(\.percent), [50, 25, 25])
        XCTAssertNil(StressBreakdown.make([]))
    }

    func testBlocksJoinMinutesAndHideLoneWakeMinutes() {
        let blocks = SleepSegment.blocks([.awake, .awake, .light, .awake, .deep, .deep, .rem, .awake, .awake])
        XCTAssertEqual(blocks, [
            SleepSegment(stage: .awake, startMinute: 0, minutes: 2),
            SleepSegment(stage: .light, startMinute: 2, minutes: 2),
            SleepSegment(stage: .deep, startMinute: 4, minutes: 2),
            SleepSegment(stage: .rem, startMinute: 6, minutes: 1),
            SleepSegment(stage: .awake, startMinute: 7, minutes: 2)
        ])
    }

    func testAnalyzedNightGetsAGraphCoveringTheWholeNight() throws {
        // 7 hours: slow steady early (deep-like), fast jumpy late (REM-like).
        let night: [Double] = (0..<420).map { minute in
            if (20..<60).contains(minute) || (100..<140).contains(minute) { return 48 }
            if (320..<350).contains(minute) || (380..<410).contains(minute) { return 62 + (minute % 2 == 0 ? -6 : 6) }
            return 56 + (minute % 2 == 0 ? -1 : 1)
        }
        let minutes = night.enumerated().map { MinuteHeartRate(time: start.addingTimeInterval(Double($0.offset) * 60), bpm: $0.element) }
        let detail = SleepAnalysis.analyze(minutes: minutes, start: start, end: start.addingTimeInterval(420 * 60))
        let graph = try XCTUnwrap(detail.hypnogram)
        XCTAssertEqual(graph.first?.startMinute, 0)
        XCTAssertEqual(graph.map(\.minutes).reduce(0, +), detail.inBedMinutes)
        XCTAssertTrue(graph.contains { $0.stage == .deep })
        XCTAssertTrue(graph.contains { $0.stage == .rem })
        // Blocks follow each other with no gaps.
        for (a, b) in zip(graph, graph.dropFirst()) { XCTAssertEqual(a.startMinute + a.minutes, b.startMinute) }
    }

    func testOlderSavedNightsStillLoad() throws {
        let json = #"{"bedtime":0,"wakeTime":3600,"inBedMinutes":60,"asleepMinutes":55,"latencyMinutes":5,"awakeMinutes":0,"disturbances":0}"#
        let detail = try JSONDecoder().decode(SleepDetail.self, from: Data(json.utf8))
        XCTAssertNil(detail.hypnogram)
    }
}
