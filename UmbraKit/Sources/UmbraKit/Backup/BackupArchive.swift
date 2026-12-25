import Foundation

/// One snapshot of everything that makes Umbra yours: settings, profile, body numbers,
/// training, recipes, photos and (when there's room) recent heart-rate days.
///
/// It is written to two places that survive deleting the app:
/// the Keychain ("lifeboat", small and automatic) and Umbra's own Backups folder in Files (full copy).
public struct BackupArchive: Codable, Equatable, Sendable {
    public static let formatVersion = 1

    public var version: Int
    public var createdAt: Date
    /// Saved settings, one blob per store ("standard", "group"). Each blob is a property list.
    public var domains: [String: Data]
    /// Files by their path inside the backup, such as "Kitchen/recipes.json".
    public var files: [String: Data]

    public init(createdAt: Date = Date(), domains: [String: Data] = [:], files: [String: Data] = [:]) {
        self.version = Self.formatVersion
        self.createdAt = createdAt
        self.domains = domains
        self.files = files
    }

    /// Size of everything inside, in bytes.
    public var byteCount: Int {
        domains.values.reduce(0) { $0 + $1.count } + files.values.reduce(0) { $0 + $1.count }
    }

    public var isEmpty: Bool { domains.isEmpty && files.isEmpty }

    // MARK: Encoding

    public enum ArchiveError: Error, Equatable {
        case notABackup
        case newerVersion(Int)
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    public static func decoded(from data: Data) throws -> BackupArchive {
        let archive: BackupArchive
        do {
            archive = try JSONDecoder().decode(BackupArchive.self, from: data)
        } catch {
            throw ArchiveError.notABackup
        }
        guard archive.version <= formatVersion else { throw ArchiveError.newerVersion(archive.version) }
        // Never write outside Umbra's own folders, whatever the file says.
        var safe = archive
        safe.files = archive.files.filter { BackupPolicy.isSafePath($0.key) }
        return safe
    }

    // MARK: Fitting

    /// A copy that fits in `limit` bytes. Settings always stay. Files are added in order of
    /// importance (data first, then your photo, recipe photos, newest heart-rate days),
    /// skipping any that no longer fit.
    public func fitted(within limit: Int) -> BackupArchive {
        var result = BackupArchive(createdAt: createdAt, domains: domains)
        var used = result.byteCount
        for path in BackupPolicy.ordered(Array(files.keys), sizes: files.mapValues(\.count)) {
            guard let data = files[path] else { continue }
            if used + data.count <= limit {
                result.files[path] = data
                used += data.count
            }
        }
        return result
    }
}

/// Which settings and files go into a backup, and in what order they matter.
public enum BackupPolicy {
    /// Keys iOS and system frameworks put in the app's settings. They are not yours.
    static let systemKeyPrefixes = ["Apple", "NS", "AK", "PK", "com.apple.", "WebKit", "INNext", "MSV", "METAL_", "_"]

    /// Keys about the backup itself, which must not be copied back.
    public static let privateKeyPrefix = "umbra.backup."

    /// Where you are stays on the phone. A new phone asks iOS again.
    static let locationKeys: Set<String> = ["umbra.lastLatitude", "umbra.lastLongitude"]

    public static func includesSetting(_ key: String) -> Bool {
        if key.hasPrefix(privateKeyPrefix) || locationKeys.contains(key) { return false }
        return !systemKeyPrefixes.contains { key.hasPrefix($0) }
    }

    /// Keeps only the settings that belong in a backup.
    public static func filterSettings<V>(_ settings: [String: V]) -> [String: V] {
        settings.filter { includesSetting($0.key) }
    }

    /// 0 = your data, 1 = profile photo, 2 = recipe photos, 3 = heart-rate days.
    public static func importance(of path: String) -> Int {
        let lower = path.lowercased()
        if lower.contains("/readings/") || lower.hasPrefix("readings/") { return 3 }
        if lower.contains("/images/") { return 2 }
        if lower.contains("profile-photo") { return 1 }
        return 0
    }

    /// Most important first. Heart-rate days newest first; others smallest first.
    public static func ordered(_ paths: [String], sizes: [String: Int]) -> [String] {
        paths.sorted { a, b in
            let ia = importance(of: a), ib = importance(of: b)
            if ia != ib { return ia < ib }
            if ia == 3 { return a > b }
            let sa = sizes[a] ?? 0, sb = sizes[b] ?? 0
            return sa != sb ? sa < sb : a < b
        }
    }

    /// A relative path with no way out of its folder.
    public static func isSafePath(_ path: String) -> Bool {
        guard !path.isEmpty, !path.hasPrefix("/"), !path.contains("\\") else { return false }
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return parts.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    /// File name for the full backup of a day, such as "Umbra Backup 2026-12-20.umbra".
    public static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "Umbra Backup %04d-%02d-%02d.umbra", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Of the backup files in a folder, the ones to delete so only the newest `keep` stay.
    public static func outdated(_ names: [String], keep: Int) -> [String] {
        let backups = names.filter { $0.hasPrefix("Umbra Backup ") && $0.hasSuffix(".umbra") }.sorted(by: >)
        return Array(backups.dropFirst(max(keep, 0)))
    }

    /// Whether enough time has passed to back up again.
    public static func isDue(last: Date?, now: Date, every interval: TimeInterval) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= interval || now < last
    }
}
