import Foundation
import Security
import UIKit
import UmbraKit

/// Keeps your data safe when Umbra is deleted or reinstalled.
///
/// Two layers:
/// 1. **Lifeboat** — a small copy (profile, body, settings, training, recipes, your photo)
///    in the iPhone's Keychain. The Keychain is not wiped when an app is deleted, so a fresh
///    install finds it and puts everything back on its own. Works as long as you sideload with
///    the same Apple ID.
/// 2. **Full backup** — also recipe photos and recent heart-rate days, written by itself to
///    Files → On My iPhone → Umbra → Backups. Restore it from Settings any time, even on another
///    phone or Apple ID. iOS deletes that folder together with the app, so "Export backup"
///    is there to put a copy somewhere else.
enum BackupService {
    /// Small enough for the Keychain.
    static let lifeboatLimit = 1_000_000
    /// Full backup: big enough for every recipe photo and a few weeks of heart rate.
    static let folderLimit = 60_000_000
    static let keepFiles = 3
    /// A full backup is bigger, so it's written a few times a day, not every time you leave.
    static let fullInterval: TimeInterval = 6 * 3600
    static let interval: TimeInterval = 10 * 60

    private static let keychainService = "app.umbra.lifeboat"
    private static let keychainAccount = "backup"
    private static let queue = DispatchQueue(label: "app.umbra.backup", qos: .utility)

    private enum Keys {
        static let installed = BackupPolicy.privateKeyPrefix + "installed"
        static let lastBackup = BackupPolicy.privateKeyPrefix + "last"
        static let folderBookmark = BackupPolicy.privateKeyPrefix + "folder"
        static let lastFolderBackup = BackupPolicy.privateKeyPrefix + "lastFolder"
        static let lastFolderError = BackupPolicy.privateKeyPrefix + "folderError"
        static let restoredFrom = BackupPolicy.privateKeyPrefix + "restoredFrom"
    }

    static var isEnabled: Bool { !ProcessInfo.processInfo.arguments.contains("-UITests") }

    // MARK: - Status (for Settings)

    static var lastBackup: Date? { UserDefaults.standard.object(forKey: Keys.lastBackup) as? Date }
    static var lastFolderBackup: Date? { UserDefaults.standard.object(forKey: Keys.lastFolderBackup) as? Date }
    static var folderError: String? { UserDefaults.standard.string(forKey: Keys.lastFolderError) }

    /// The folder Umbra makes itself. Visible in the Files app.
    static var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Backups", isDirectory: true)
    }

    /// Opens the Files app on the backups.
    @MainActor
    static func showInFiles(failed: @escaping @MainActor @Sendable () -> Void) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var address = URLComponents()
        address.scheme = "shareddocuments"
        address.host = ""
        address.path = folder.path
        guard let url = address.url else { return failed() }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened { Task { @MainActor in failed() } }
        }
    }

    // MARK: - Fresh install

    /// Runs before anything loads. On a fresh install with a lifeboat in the Keychain,
    /// puts everything back. Returns the date of the restored backup.
    @discardableResult
    static func restoreIfFreshInstall() -> Date? {
        guard isEnabled else { return nil }
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: Keys.installed) == nil else { return nil }
        defaults.set(true, forKey: Keys.installed)
        // An older Umbra that already has data (first time with backups): nothing to restore.
        guard defaults.object(forKey: "umbra.profile") == nil,
              defaults.object(forKey: "umbra.settings") == nil,
              let archive = try? readLifeboat(), !archive.isEmpty else { return nil }
        apply(archive)
        defaults.set(archive.createdAt, forKey: Keys.restoredFrom)
        AppLog.info("Restored lifeboat from \(archive.createdAt)", "backup")
        return archive.createdAt
    }

    // MARK: - Backing up

    /// Call when the app goes to the background. Does nothing if it backed up recently.
    @MainActor
    static func backUpIfDue() {
        guard isEnabled, BackupPolicy.isDue(last: lastBackup, now: Date(), every: interval) else { return }
        backUpNow(full: folderError != nil || BackupPolicy.isDue(last: lastFolderBackup, now: Date(), every: fullInterval))
    }

    /// Writes the lifeboat and the full backup. Runs in the background.
    @MainActor
    static func backUpNow(full: Bool = true, completion: (@MainActor @Sendable () -> Void)? = nil) {
        guard isEnabled else { return }
        let task = UIApplication.shared.beginBackgroundTask(withName: "Umbra backup")
        queue.async {
            let archive = gather(within: full ? folderLimit : lifeboatLimit)
            writeLifeboat(archive.fitted(within: lifeboatLimit))
            UserDefaults.standard.set(Date(), forKey: Keys.lastBackup)
            if full { writeFull(archive) }
            Task { @MainActor in
                completion?()
                UIApplication.shared.endBackgroundTask(task)
            }
        }
    }

    // MARK: - Full backup

    private static func writeFull(_ archive: BackupArchive) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try write(archive, into: folder)
            UserDefaults.standard.set(archive.createdAt, forKey: Keys.lastFolderBackup)
            UserDefaults.standard.removeObject(forKey: Keys.lastFolderError)
        } catch {
            UserDefaults.standard.set("Last full backup failed. Is your iPhone full?", forKey: Keys.lastFolderError)
            AppLog.error("Full backup failed: \(error.localizedDescription)", "backup")
        }
        writeToChosenFolder(archive)
    }

    /// Older versions let you pick a folder, such as one in iCloud Drive. If you did, it keeps getting a copy.
    private static func resolveFolder() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: Keys.folderBookmark) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: Keys.folderBookmark)
        }
        return url
    }

    private static func writeToChosenFolder(_ archive: BackupArchive) {
        guard let chosen = resolveFolder() else { return }
        let scoped = chosen.startAccessingSecurityScopedResource()
        defer { if scoped { chosen.stopAccessingSecurityScopedResource() } }
        do {
            try write(archive, into: chosen)
        } catch {
            AppLog.error("Copy to the chosen folder failed: \(error.localizedDescription)", "backup")
        }
    }

    /// Writes today's file and clears out the oldest ones.
    private static func write(_ archive: BackupArchive, into folder: URL) throws {
        let data = try pack(archive)
        let target = folder.appendingPathComponent(BackupPolicy.fileName(for: archive.createdAt))
        var writeError: Error?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &coordinationError) { url in
            do { try data.write(to: url, options: .atomic) } catch { writeError = error }
        }
        if let error = writeError ?? coordinationError { throw error }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for old in BackupPolicy.outdated(names, keep: keepFiles) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(old))
        }
    }

    // MARK: - Export and restore from a file

    /// A full backup file in the temporary folder, for the share sheet.
    static func exportFile() throws -> URL {
        let archive = gather(within: folderLimit)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(BackupPolicy.fileName(for: archive.createdAt))
        try pack(archive).write(to: url, options: .atomic)
        return url
    }

    /// Reads a backup file picked in Files.
    static func readFile(_ url: URL) throws -> BackupArchive {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= folderLimit * 2 else { throw BackupArchive.ArchiveError.notABackup }
        return try unpack(Data(contentsOf: url))
    }

    /// Replaces everything with the backup. Umbra must be reopened afterwards.
    static func restore(_ archive: BackupArchive) {
        apply(archive)
        UserDefaults.standard.set(archive.createdAt, forKey: Keys.restoredFrom)
        // So the restored data is the new lifeboat straight away.
        writeLifeboat(archive.fitted(within: lifeboatLimit))
        UserDefaults.standard.synchronize()
        AppLog.info("Restored file from \(archive.createdAt)", "backup")
    }

    // MARK: - What goes in

    private static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }

    /// Folders in the backup and where they live on the phone.
    private static var roots: [(prefix: String, folder: URL, include: (String) -> Bool)] {
        [
            ("Kitchen", SharedContainer.folder(named: "Kitchen"), { _ in true }),
            // Only your photo and heart rate: the Coach model is big and downloads again.
            ("Support", supportFolder, { $0.hasPrefix("profile-photo.") || $0.hasPrefix("Readings/") })
        ]
    }

    /// Reads only what fits, most important first: a year of heart rate would fill the memory.
    private static func gather(within limit: Int) -> BackupArchive {
        var archive = BackupArchive()
        let standard = BackupPolicy.filterSettings(
            UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]
        )
        if let data = plist(standard) { archive.domains["standard"] = data }
        let group = BackupPolicy.filterSettings(
            SharedContainer.defaults.persistentDomain(forName: SharedContainer.groupID) ?? [:]
        )
        if let data = plist(group) { archive.domains["group"] = data }

        var found: [String: URL] = [:]
        var sizes: [String: Int] = [:]
        for root in roots {
            for (relative, size) in files(in: root.folder) where root.include(relative) {
                let path = "\(root.prefix)/\(relative)"
                found[path] = root.folder.appendingPathComponent(relative)
                sizes[path] = size
            }
        }
        var used = archive.byteCount
        for path in BackupPolicy.ordered(Array(sizes.keys), sizes: sizes) {
            guard let url = found[path], used + (sizes[path] ?? 0) <= limit,
                  let data = try? Data(contentsOf: url), used + data.count <= limit else { continue }
            archive.files[path] = data
            used += data.count
        }
        return archive
    }

    private static func apply(_ archive: BackupArchive) {
        if let data = archive.domains["standard"], let values = dictionary(data) {
            for (key, value) in BackupPolicy.filterSettings(values) { UserDefaults.standard.set(value, forKey: key) }
        }
        if let data = archive.domains["group"], let values = dictionary(data) {
            let group = SharedContainer.defaults
            for (key, value) in BackupPolicy.filterSettings(values) { group.set(value, forKey: key) }
        }
        for (path, data) in archive.files where BackupPolicy.isSafePath(path) {
            let parts = path.split(separator: "/", maxSplits: 1).map(String.init)
            guard parts.count == 2, let root = roots.first(where: { $0.prefix == parts[0] }),
                  // Only what a backup of Umbra can hold, so a made-up file can't put anything else on the phone.
                  root.include(parts[1]) else { continue }
            let target = root.folder.appendingPathComponent(parts[1])
            try? FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: target, options: .atomic)
        }
    }

    private static func files(in folder: URL) -> [(path: String, size: Int)] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys)) else { return [] }
        let base = folder.standardizedFileURL.path
        var result: [(path: String, size: Int)] = []
        for case let url as URL in walker {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(base + "/") else { continue }
            result.append((path: String(path.dropFirst(base.count + 1)), size: values.fileSize ?? 0))
        }
        return result
    }

    // MARK: - Packing (compressed so it stays small)

    private static func pack(_ archive: BackupArchive) throws -> Data {
        try (archive.encoded() as NSData).compressed(using: .lzfse) as Data
    }

    private static func unpack(_ data: Data) throws -> BackupArchive {
        if let plain = try? (data as NSData).decompressed(using: .lzfse) as Data,
           let archive = try? BackupArchive.decoded(from: plain) {
            return archive
        }
        return try BackupArchive.decoded(from: data)
    }

    private static func plist(_ values: [String: Any]) -> Data? {
        try? PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
    }

    private static func dictionary(_ data: Data) -> [String: Any]? {
        (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any]
    }

    // MARK: - Keychain

    private static func keychainQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
    }

    private static func writeLifeboat(_ archive: BackupArchive) {
        guard let data = try? pack(archive) else { return }
        let query = keychainQuery()
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(update) { $1 } as CFDictionary, nil)
        }
        if status != errSecSuccess { AppLog.error("Keychain write failed (\(status))", "backup") }
    }

    private static func readLifeboat() throws -> BackupArchive? {
        var query = keychainQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return try unpack(data)
    }

    /// The date of the backup restored on this install, shown once as a welcome-back note.
    static func takeRestoredDate() -> Date? {
        let date = UserDefaults.standard.object(forKey: Keys.restoredFrom) as? Date
        UserDefaults.standard.removeObject(forKey: Keys.restoredFrom)
        return date
    }
}
