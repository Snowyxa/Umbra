import XCTest
@testable import UmbraKit

final class BackupTests: XCTestCase {
    private func bytes(_ count: Int) -> Data { Data(repeating: 7, count: count) }

    func testRoundTripKeepsEverything() throws {
        let archive = BackupArchive(
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            domains: ["standard": Data("prefs".utf8)],
            files: ["Kitchen/recipes.json": Data("[]".utf8), "Support/profile-photo.png": bytes(10)]
        )
        let back = try BackupArchive.decoded(from: archive.encoded())
        XCTAssertEqual(back, archive)
    }

    func testRejectsFilesThatAreNotBackups() {
        XCTAssertThrowsError(try BackupArchive.decoded(from: Data("hello".utf8))) { error in
            XCTAssertEqual(error as? BackupArchive.ArchiveError, .notABackup)
        }
    }

    func testRejectsBackupsFromANewerUmbra() throws {
        var archive = BackupArchive()
        archive.version = BackupArchive.formatVersion + 1
        XCTAssertThrowsError(try BackupArchive.decoded(from: archive.encoded())) { error in
            XCTAssertEqual(error as? BackupArchive.ArchiveError, .newerVersion(BackupArchive.formatVersion + 1))
        }
    }

    func testDropsPathsThatEscapeTheFolder() throws {
        let archive = BackupArchive(files: ["Kitchen/recipes.json": bytes(1), "../evil": bytes(1), "/etc/x": bytes(1), "Kitchen/../../x": bytes(1)])
        let back = try BackupArchive.decoded(from: archive.encoded())
        XCTAssertEqual(Array(back.files.keys), ["Kitchen/recipes.json"])
    }

    func testFittingKeepsDataBeforePhotosAndReadings() {
        let archive = BackupArchive(
            domains: ["standard": bytes(100)],
            files: [
                "Kitchen/recipes.json": bytes(300),
                "Support/profile-photo.png": bytes(200),
                "Kitchen/Images/a.jpg": bytes(250),
                "Support/Readings/2026-12-19.json": bytes(150),
                "Support/Readings/2026-12-20.json": bytes(150)
            ]
        )
        let small = archive.fitted(within: 760)
        XCTAssertEqual(Set(small.files.keys), ["Kitchen/recipes.json", "Support/profile-photo.png", "Support/Readings/2026-12-20.json"])
        XCTAssertLessThanOrEqual(small.byteCount, 760)
        XCTAssertEqual(small.domains, archive.domains)
    }

    func testFittingWithRoomKeepsAll() {
        let archive = BackupArchive(files: ["a.json": bytes(5), "Support/Readings/x.json": bytes(5)])
        XCTAssertEqual(archive.fitted(within: 1_000), archive)
    }

    func testSystemSettingsAreLeftOut() {
        let kept = BackupPolicy.filterSettings([
            "umbra.profile": 1, "appIconID": 2, "kitchenEnabled": 3,
            "AppleLanguages": 4, "NSInterfaceStyle": 5, "com.apple.x": 6, "umbra.backup.folder": 7
        ])
        XCTAssertEqual(Set(kept.keys), ["umbra.profile", "appIconID", "kitchenEnabled"])
    }

    func testYourLocationStaysOutOfBackups() {
        // The same filter runs when restoring, so an older backup that still has it just skips it.
        let kept = BackupPolicy.filterSettings(["umbra.profile": 1.0, "umbra.lastLatitude": 51.05, "umbra.lastLongitude": 3.72])
        XCTAssertEqual(kept, ["umbra.profile": 1.0])
    }

    func testSafePaths() {
        XCTAssertTrue(BackupPolicy.isSafePath("Kitchen/Images/a.jpg"))
        XCTAssertFalse(BackupPolicy.isSafePath(""))
        XCTAssertFalse(BackupPolicy.isSafePath("a//b"))
        XCTAssertFalse(BackupPolicy.isSafePath("./a"))
    }

    func testDailyFileNameAndCleanup() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        let date = Date(timeIntervalSince1970: 1_797_800_000) // 20 Dec 2026
        XCTAssertEqual(BackupPolicy.fileName(for: date, calendar: calendar), "Umbra Backup 2026-12-20.umbra")

        let names = ["Umbra Backup 2026-12-18.umbra", "Umbra Backup 2026-12-20.umbra", "notes.txt", "Umbra Backup 2026-12-19.umbra"]
        XCTAssertEqual(BackupPolicy.outdated(names, keep: 2), ["Umbra Backup 2026-12-18.umbra"])
        XCTAssertEqual(BackupPolicy.outdated(names, keep: 5), [])
    }

    func testIsDue() {
        let now = Date(timeIntervalSince1970: 10_000)
        XCTAssertTrue(BackupPolicy.isDue(last: nil, now: now, every: 600))
        XCTAssertFalse(BackupPolicy.isDue(last: now.addingTimeInterval(-60), now: now, every: 600))
        XCTAssertTrue(BackupPolicy.isDue(last: now.addingTimeInterval(-601), now: now, every: 600))
        XCTAssertTrue(BackupPolicy.isDue(last: now.addingTimeInterval(60), now: now, every: 600))
    }
}
