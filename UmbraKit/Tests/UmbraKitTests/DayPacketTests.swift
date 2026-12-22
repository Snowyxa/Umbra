import XCTest
@testable import UmbraKit

final class DayPacketTests: XCTestCase {
    let calendar = TestSupport.calendar
    let day = DayKey(year: 2026, month: 12, day: 21)

    func testAveragesPerMinuteAndLeavesOutTheName() throws {
        let start = day.startDate(in: calendar)
        let readings = [HeartReading(time: start.addingTimeInterval(60), bpm: 50), HeartReading(time: start.addingTimeInterval(90), bpm: 60),
                        HeartReading(time: start.addingTimeInterval(-30), bpm: 99)]
        let body = [BodySample(time: start.addingTimeInterval(61), motion: 0.5, gravity: (0, 0, 1), skinTemperature: 33)]
        var profile = UserProfile()
        profile.name = "Somebody"
        let packet = DayPacket.make(day: day, calendar: calendar, readings: readings, body: body, summary: nil,
                                    profile: profile, appVersion: "0.1", firmware: "50.41.1.0")
        XCTAssertEqual(packet.minutes, [.init(m: 1, bpm: 55, rmssd: nil, motion: 0.5, temp: 33, still: false)], "Yesterday's reading stays out")
        XCTAssertEqual(packet.day, "2026-12-21")
        let text = String(decoding: try packet.encoded(), as: UTF8.self)
        XCTAssertFalse(text.contains("Somebody"))
        XCTAssertTrue(text.contains("50.41.1.0"))
    }

    func testLast24HoursLeavesOutOlderMinutes() throws {
        let start = day.startDate(in: calendar)
        let readings = [9, 11].map { HeartReading(time: start.addingTimeInterval(Double($0) * 3600), bpm: 50) }
        let packet = DayPacket.make(day: day, calendar: calendar, readings: readings, body: [], summary: nil,
                                    profile: UserProfile(), appVersion: "0.1", firmware: nil)
        let cut = packet.since(start.addingTimeInterval(10 * 3600), day: day, calendar: calendar)
        XCTAssertEqual(cut.minutes.map(\.m), [660])
        let bundle = DayPacketBundle(from: start, to: start.addingTimeInterval(86400), days: [cut])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(DayPacketBundle.self, from: bundle.encoded()).days.map(\.day), ["2026-12-21"])
    }

    func testRmssdSkipsMissedBeats() throws {
        let gaps = (0..<30).map { $0 % 2 == 0 ? 1000 : 1040 }
        XCTAssertEqual(try XCTUnwrap(DayPacket.rmssd(gaps)), 40, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(DayPacket.rmssd(gaps + [2000])), 40, accuracy: 0.0001)
        XCTAssertNil(DayPacket.rmssd([1000, 1040]), "Too few beats")
    }
}
