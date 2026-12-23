import Foundation

/// The folder and settings that Umbra and its Share extension both see (an App Group).
///
/// AltStore re-signs the app with its own team and renames every App Group ID.
/// It writes the real IDs into the `ALTAppGroups` key of each Info.plist, so we read that first.
enum SharedContainer {
    static let fallbackGroupID = "group.app.umbra.personal"

    /// The first group ID that really opens a shared folder.
    ///
    /// The app and the extension must agree on it, or a recipe saved from the Share sheet lands in a
    /// folder the app never looks in. So both collect every ID they can find, put them in the same
    /// order, and take the first one iOS accepts.
    static let groupID: String = {
        let ids = candidates()
        return ids.first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
            ?? ids.first ?? fallbackGroupID
    }()

    /// False when the installer left the app group out: then the Share sheet and the app can't share files.
    static var isShared: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) != nil
    }

    private static func candidates() -> [String] {
        var found: [String] = []
        // Inside the extension the app itself sits two folders up: Umbra.app/PlugIns/UmbraShare.appex.
        var bundles = [Bundle.main.bundleURL]
        if Bundle.main.bundleURL.pathExtension == "appex" {
            bundles.append(Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent())
        }
        for bundle in bundles {
            if let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Info.plist")),
               let groups = info["ALTAppGroups"] as? [String] {
                found += groups
            }
            found += profileGroups(in: bundle)
        }
        found.append(fallbackGroupID)
        let unique = Set(found.filter { !$0.isEmpty })
        // Umbra's own group first, then alphabetical: the same order in both processes.
        return unique.sorted { a, b in
            let first = a.contains(fallbackGroupID), second = b.contains(fallbackGroupID)
            return first == second ? a < b : first
        }
    }

    /// The group IDs the installer really signed for, from the provisioning profile inside the bundle.
    private static func profileGroups(in bundle: URL) -> [String] {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil),
              let entitlements = (plist as? [String: Any])?["Entitlements"] as? [String: Any] else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }

    /// Where `folder(named:)` pointed on installs without a shared folder.
    static func privateFolder(named name: String) -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name, isDirectory: true)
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

    /// The colours of the theme you picked, for the Share sheet. The app writes them, the extension reads them.
    static var shareColors: ShareColors {
        get {
            guard let data = defaults.data(forKey: "shareColors"),
                  let colors = try? JSONDecoder().decode(ShareColors.self, from: data) else { return ShareColors() }
            return colors
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "shareColors") }
    }

    /// The Kitchen switch from Settings. The extension can't hide itself, so it reads this.
    static var kitchenEnabled: Bool {
        get { defaults.object(forKey: "kitchenEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "kitchenEnabled") }
    }
}

/// The few colours the Share sheet needs, as 0xRRGGBB. Starts as Umbra's own look.
struct ShareColors: Codable, Equatable {
    var isLight = false
    var ink: UInt32 = 0x0B1218
    var line: UInt32 = 0x1C2830
    var paper: UInt32 = 0xEAF4F8
    var mist: UInt32 = 0x8A9BA4
    var accent: UInt32 = 0x7FE0FF
}
