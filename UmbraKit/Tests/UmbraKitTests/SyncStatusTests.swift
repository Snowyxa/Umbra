import XCTest
@testable import UmbraKit

final class SyncStatusTests: XCTestCase {
    let calendar = TestSupport.calendar
    let now = TestSupport.date(2026, 12, 13, 10, 42)

    func testNeverSynced() {
        let status = SyncStatus.make(lastSync: nil, now: now, calendar: calendar, uses24Hour: true)
        XCTAssertEqual(status.state, .never)
        XCTAssertEqual(status.title, "Not synced yet")
    }

    func testCaughtUpWithinFifteenMinutes() {
        let status = SyncStatus.make(lastSync: now.addingTimeInterval(-5 * 60), now: now, calendar: calendar, uses24Hour: true)
        XCTAssertEqual(status.state, .caughtUp)
        XCTAssertEqual(status.title, "Data caught up")
        XCTAssertEqual(status.detail, "Synced today 10:37")
    }

    func testExactlyFifteenMinutesIsStillCaughtUp() {
        XCTAssertEqual(SyncStatus.make(lastSync: now.addingTimeInterval(-15 * 60), now: now, calendar: calendar, uses24Hour: true).state, .caughtUp)
        XCTAssertEqual(SyncStatus.make(lastSync: now.addingTimeInterval(-15 * 60 - 1), now: now, calendar: calendar, uses24Hour: true).state, .behind)
    }

    func testBehindYesterday() {
        let status = SyncStatus.make(lastSync: TestSupport.date(2026, 12, 12, 21, 40), now: now, calendar: calendar, uses24Hour: true)
        XCTAssertEqual(status.state, .behind)
        XCTAssertEqual(status.title, "Not synced")
        XCTAssertEqual(status.detail, "Last synced yesterday 21:40")
    }

    func testLastSyncedLabels() {
        XCTAssertEqual(SyncStatus.lastSyncedLabel(nil, now: now, calendar: calendar, uses24Hour: true), "Never")
        XCTAssertEqual(SyncStatus.lastSyncedLabel(TestSupport.date(2026, 12, 13, 8, 5), now: now, calendar: calendar, uses24Hour: true), "Today 08:05")
        XCTAssertEqual(SyncStatus.lastSyncedLabel(TestSupport.date(2026, 12, 10, 8, 15), now: now, calendar: calendar, uses24Hour: true), "Dec 10, 08:15")
        XCTAssertEqual(SyncStatus.lastSyncedLabel(TestSupport.date(2026, 12, 13, 21, 5), now: now, calendar: calendar, uses24Hour: false), "Today 9:05 PM")
    }

    func testOlderDayDetail() {
        let status = SyncStatus.make(lastSync: TestSupport.date(2026, 12, 10, 8, 15), now: now, calendar: calendar, uses24Hour: true)
        XCTAssertEqual(status.detail, "Last synced on Dec 10, 08:15")
    }

    func testBandWithDataLeftIsSyncingNotCaughtUp() {
        let now = TestSupport.date(2026, 12, 21, 12, 0)
        let status = SyncStatus.make(lastSync: now, now: now, calendar: calendar, uses24Hour: true, bandHasMore: true)
        XCTAssertEqual(status.state, .syncing, "a live reading a second ago doesn't mean the band's memory is in")
    }

    func testDot() {
        XCTAssertEqual(SyncStatus.Dot.make(connected: true, bandHasMore: false), .synced)
        XCTAssertEqual(SyncStatus.Dot.make(connected: true, bandHasMore: true), .syncing)
        XCTAssertEqual(SyncStatus.Dot.make(connected: false, bandHasMore: true), .disconnected)
    }
}

final class AppSettingsTests: XCTestCase {
    func testDefaults() {
        let settings = AppSettings()
        XCTAssertTrue(settings.showDemoData)
        XCTAssertEqual(settings.bandName, "My band")
        XCTAssertFalse(settings.broadcastHeartRate)
        XCTAssertEqual(settings.sleepGoal, .perform)
        XCTAssertEqual(settings.vortexStyle, .galaxy)
        XCTAssertEqual(settings.vortexTilt, 60)
    }

    func testVortexTiltStaysInRange() throws {
        let saved = #"{"vortexTilt":120}"#
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: Data(saved.utf8)).vortexTilt, 80)
    }

    func testRoundTrip() throws {
        var settings = AppSettings()
        settings.bandName = "Shadow"
        settings.alarmHour = 6
        settings.broadcastHeartRate = true
        settings.vortexStyle = .stellarator
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(AppSettings.self, from: data), settings)
    }

    func testOlderSavedSettingsKeepTheirValues() throws {
        // Saved by an earlier version that had no band name or broadcast setting.
        let old = #"{"showDemoData":false,"alarmIsOn":true,"alarmHour":6,"alarmMinute":30,"sleepGoal":"peak","baselineSleepHours":8.5}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8))
        XCTAssertFalse(settings.showDemoData)
        XCTAssertEqual(settings.alarmHour, 6)
        XCTAssertEqual(settings.alarmMinute, 30)
        XCTAssertEqual(settings.sleepGoal, .peak)
        XCTAssertEqual(settings.bandName, "My band")
        XCTAssertFalse(settings.broadcastHeartRate)
        XCTAssertEqual(settings.vortexStyle, .galaxy, "Older settings get the galaxy")
    }

    func testCleanBandName() {
        XCTAssertEqual(AppSettings.cleanBandName("  Shadow  "), "Shadow")
        XCTAssertEqual(AppSettings.cleanBandName("   "), "My band")
        XCTAssertEqual(AppSettings.cleanBandName(String(repeating: "a", count: 40)).count, 24)
    }
}

final class DeviceInformationTests: XCTestCase {
    func testReadsTextAndStripsPadding() {
        XCTAssertEqual(DeviceInformation.text(Array("50.42.1.0".utf8) + [0, 0]), "50.42.1.0")
        XCTAssertEqual(DeviceInformation.text(Array(" WHOOP MG ".utf8)), "WHOOP MG")
        XCTAssertNil(DeviceInformation.text([0, 0]))
        XCTAssertNil(DeviceInformation.text([0xFF, 0xFE]))
    }

    func testKnownCharacteristics() {
        XCTAssertEqual(DeviceInformation.characteristics["2A26"], "firmware")
        XCTAssertEqual(DeviceInformation.characteristics["2A25"], "serial")
    }

    func testBroadcastFrame() throws {
        let on = DeviceInformation.broadcastFrame(enabled: true, sequence: 9)
        XCTAssertEqual(on.payload, [0x23, 9, 0x0E, 0x01, 0x01, 0x00, 0x00, 0x00])
        XCTAssertEqual(DeviceInformation.broadcastFrame(enabled: false, sequence: 9).payload[4], 0x00)
        XCTAssertNoThrow(try WhoopFrame.decode(on.encoded()))
    }

    func testBatteryLevelsMatchTheBarColours() {
        XCTAssertEqual(BatteryIndicator(percent: 51, isCharging: false).level, .high)
        XCTAssertEqual(BatteryIndicator(percent: 49, isCharging: false).level, .medium)
        XCTAssertEqual(BatteryIndicator(percent: 19, isCharging: false).level, .low)
    }

}
