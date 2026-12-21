import XCTest
@testable import UmbraKit

final class NoticeTests: XCTestCase {
    let calendar = TestSupport.calendar
    let today = DayKey(year: 2026, month: 12, day: 22)
    let now = TestSupport.date(2026, 12, 22, 8, 0)

    private func night(_ back: Int, rhr: Double = 50, breathing: Double = 14, hrv: Double = 80, recovery: Double? = 70,
                       wake: Date? = nil) -> DaySummary {
        let woke = wake ?? now.addingTimeInterval(-3600 - Double(back) * 86400)
        return DaySummary(day: today.adding(days: -back, calendar: calendar), recovery: recovery, sleepHours: 7.5, hrv: hrv,
                          restingHeartRate: rhr, respiratoryRate: breathing,
                          sleep: SleepDetail(bedtime: woke.addingTimeInterval(-8 * 3600), wakeTime: woke, inBedMinutes: 480,
                                             asleepMinutes: 450, latencyMinutes: 10, awakeMinutes: 30, disturbances: 3))
    }

    private var history: [DaySummary] { (1...14).map { night($0, rhr: 50 + Double($0 % 3), breathing: 14 + Double($0 % 2) * 0.2) } }

    func testBatteryWarnsOncePerStep() {
        XCTAssertNil(NoticeRules.battery(percent: 25, isCharging: false, warned: nil).warn)
        let first = NoticeRules.battery(percent: 20, isCharging: false, warned: nil)
        XCTAssertEqual(first.warn, 20)
        XCTAssertNil(NoticeRules.battery(percent: 19, isCharging: false, warned: first.warned).warn, "Not again at 19%")
        let second = NoticeRules.battery(percent: 9, isCharging: false, warned: first.warned)
        XCTAssertEqual(second.warn, 10)
        XCTAssertNil(NoticeRules.battery(percent: 8, isCharging: false, warned: second.warned).warn)
    }

    func testBatteryResetsAfterCharging() {
        let charged = NoticeRules.battery(percent: 15, isCharging: true, warned: 20)
        XCTAssertNil(charged.warn, "No warning on the charger")
        XCTAssertNil(charged.warned)
        XCTAssertNil(NoticeRules.battery(percent: 90, isCharging: false, warned: 10).warned)
    }

    func testMorningMessage() {
        let message = NoticeRules.morning(today: night(0), history: history, now: now, enabled: Notice.defaults)
        XCTAssertEqual(message?.title, "Recovery 70%")
        XCTAssertEqual(message?.body, "You slept 7:30. Ready for a hard session.")
    }

    func testMorningWaitsUntilTheNightIsOverAndNotTooLate() {
        let justWoke = night(0, wake: now.addingTimeInterval(-60))
        XCTAssertNil(NoticeRules.morning(today: justWoke, history: history, now: now, enabled: Notice.defaults))
        let hoursAgo = night(0, wake: now.addingTimeInterval(-6 * 3600))
        XCTAssertNil(NoticeRules.morning(today: hoursAgo, history: history, now: now, enabled: Notice.defaults))
    }

    func testUnusualNightReplacesTheNormalMessage() {
        let ill = night(0, rhr: 62, breathing: 17)
        XCTAssertEqual(NoticeRules.unusualSignals(today: ill, history: history), ["Resting heart rate up", "Breathing faster"])
        XCTAssertEqual(NoticeRules.morning(today: ill, history: history, now: now, enabled: Notice.defaults)?.title, "Unusual night")
        XCTAssertEqual(NoticeRules.morning(today: ill, history: history, now: now, enabled: [.morning])?.title, "Recovery 70%")
    }

    func testOneOddValueOrTooLittleHistoryIsNoAlert() {
        XCTAssertEqual(NoticeRules.unusualSignals(today: night(0, rhr: 62), history: history).count, 1)
        XCTAssertTrue(NoticeRules.unusualSignals(today: night(0, rhr: 62, breathing: 17), history: Array(history.prefix(5))).isEmpty)
    }

    func testEverythingOffSendsNothing() {
        XCTAssertNil(NoticeRules.morning(today: night(0, rhr: 62, breathing: 17), history: history, now: now, enabled: []))
    }

    func testBedtimeReminder() {
        XCTAssertEqual(NoticeRules.bedtimeReminder(bedtime: now.addingTimeInterval(3600), now: now), now.addingTimeInterval(1800))
        XCTAssertNil(NoticeRules.bedtimeReminder(bedtime: now.addingTimeInterval(600), now: now))
    }

    func testSettingsKeepNoticesAndDefaultWhenMissing() throws {
        var settings = AppSettings()
        XCTAssertEqual(settings.notices, Notice.defaults)
        settings.notices = [.bedtime]
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings)).notices, [.bedtime])
        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"alarmHour":6}"#.utf8))
        XCTAssertEqual(old.notices, Notice.defaults)
        let newer = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"notices":["morning","fromTheFuture"]}"#.utf8))
        XCTAssertEqual(newer.notices, [.morning])
    }
}
