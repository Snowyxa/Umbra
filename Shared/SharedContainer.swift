import Foundation

/// The folder and settings that Umbra and its Share extension both see (an App Group).
///
/// AltStore re-signs the app with its own team and renames every App Group ID.
/// It writes the real IDs into the `ALTAppGroups` key of each Info.plist, so we read that first.
enum SharedContainer {
    static let fallbackGroupID = "group.app.umbra.personal"

    static var groupID: String {
        if let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String],
           let first = groups.first, !first.isEmpty {
            return first
        }
        return fallbackGroupID
    }

    /// The shared folder. Falls back to the app's own folder when the group isn't set up
    /// (simulator without signing), so the app still works on its own.
    static func folder(named name: String) -> URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }

    /// The Kitchen switch from Settings. The extension can't hide itself, so it reads this.
    static var kitchenEnabled: Bool {
        get { defaults.object(forKey: "kitchenEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "kitchenEnabled") }
    }
}
