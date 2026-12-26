import Foundation

/// What the widget shows. The app writes it, the widget reads it: it can't reach the band itself.
struct WidgetNumbers: Codable, Equatable {
    var recovery: Int?
    /// 0 red, 1 yellow, 2 green. nil while recovery is still calibrating.
    var zone: Int?
    var sleep: Int?
    var strain: Double?
    /// When a new day starts: after it these numbers are yesterday's, so the widget stops showing them.
    var until: Date

    private static let key = "widgetNumbers"

    static func load() -> WidgetNumbers? {
        SharedContainer.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WidgetNumbers.self, from: $0) }
    }

    /// True when something changed.
    func save() -> Bool {
        guard self != Self.load(), let data = try? JSONEncoder().encode(self) else { return false }
        SharedContainer.defaults.set(data, forKey: Self.key)
        return true
    }
}
