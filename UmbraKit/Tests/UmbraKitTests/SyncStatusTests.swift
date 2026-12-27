import XCTest
@testable import UmbraKit

final class SyncStatusTests: XCTestCase {
    let calendar = TestSupport.calendar
    let now = TestSupport.date(2026, 12, 13, 10, 42)

    private func status(_ secondsAgo: TimeInterval?, _ link: SyncStatus.Link, more: Bool = false) -> SyncStatus {
        SyncStatus.make(lastSync: secondsAgo.map { now.addingTimeInterval(-$0) }, now: now, calendar: calendar,
                        uses24Hour: true, link: link, bandHasMore: more)
    }

    func testNeverSynced() {
        XCTAssertEqual(status(nil, .disconnected).state, .never)
        XCTAssertEqual(status(nil, .disconnected).title, "Not synced yet")
        XCTAssertEqual(status(nil, .connected, more: true).state, .syncing, "First sync ever")
    }

    func testConnectedWithNothingLeftIsCaughtUp() {
        let fresh = status(5 * 60, .connected)
        XCTAssertEqual(fresh.state, .caughtUp)
        XCTAssertEqual(fresh.title, "Data caught up")
        XCTAssertEqual(fresh.detail, "Synced today 10:37")
        XCTAssertEqual(status(3600, .connected).state, .caughtUp, "Band off the wrist: nothing to send, so not behind")
    }

    func testSmallTopUpStaysGreen() {
        XCTAssertEqual(status(20, .connected, more: true).dot, .synced, "Synced 20 s ago: no orange flash")
        XCTAssertEqual(status(65 * 60, .connected, more: true).dot, .synced, "Opening Umbra between two downloads")
        XCTAssertEqual(status(65 * 60 + 1, .connected, more: true).dot, .syncing, "A real gap shows orange")
    }

    func testReopeningTheAppDoesNotFlashRed() {
        XCTAssertEqual(status(120, .reconnecting).dot, .synced)
        XCTAssertEqual(status(3 * 3600, .reconnecting).dot, .syncing)
        XCTAssertEqual(status(120, .disconnected).dot, .disconnected, "Really gone: say so")
    }

    func testCloud() {
        XCTAssertEqual(status(10, .connected).cloud, .good)
        XCTAssertEqual(status(2 * 3600, .connected, more: true).cloud, .behind)
        XCTAssertEqual(status(10, .disconnected).cloud, .disconnected)
        XCTAssertEqual(status(nil, .disconnected).cloud, .disconnected)
    }

    func testDisconnectedKeepsTheRealSyncTime() {
        let status = SyncStatus.make(lastSync: TestSupport.date(2026, 12, 12, 21, 40), now: now, calendar: calendar, uses24Hour: true)
        XCTAssertEqual(status.state, .disconnected)
        XCTAssertEqual(status.title, "Not connected")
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
