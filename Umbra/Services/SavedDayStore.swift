import Foundation
import UmbraKit

/// The file with finished days (see `SavedDays`). Only a shortcut: iOS may delete it, and then Umbra
/// works the days out again from what the band recorded.
struct SavedDayStore: Sendable {
    private static let queue = DispatchQueue(label: "app.umbra.saveddays", qos: .utility)
    private let file: URL

    init() {
        file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("finished-days.json")
    }

    func load() -> SavedDays? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(SavedDays.self, from: data)
    }

    func save(_ days: SavedDays) {
        Self.queue.async {
            do {
                try JSONEncoder().encode(days).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                AppLog.error("Finished days not saved: \(error.localizedDescription)", "app")
            }
        }
    }

    func erase() {
        Self.queue.async { try? FileManager.default.removeItem(at: file) }
    }
}
