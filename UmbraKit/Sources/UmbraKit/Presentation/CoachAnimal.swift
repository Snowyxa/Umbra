import Foundation

/// Who the Coach is: a cat in one of six colours, a panda or a polar bear.
/// Every one has its own drawings for sitting, talking, flying and sleeping (design/companions/make.py).
public enum CoachAnimal: String, Codable, CaseIterable, Identifiable, Sendable {
    /// Umbra's first cat.
    case ice
    // Cats in the colours of the themes.
    case sakura, matcha, eclipse, pearl
    case ginger
    case panda, polarBear

    /// One page of drawings.
    public enum Sheet: String, CaseIterable, Sendable {
        case sitting, talking, flying, resting
    }

    public var id: String { rawValue }

    public var title: String { self == .polarBear ? "Polar bear" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    public var isCat: Bool { self != .panda && self != .polarBear }

    /// For VoiceOver: "Ginger cat", "Panda".
    public var spokenName: String { isCat ? title + " cat" : title }

    /// The picture file in the app.
    public func file(_ sheet: Sheet) -> String { "\(rawValue)-\(sheet.rawValue).png" }

    /// The little scene behind it in the Coach button (drawn by design/companions/scenes.py).
    public var sceneFile: String { "\(rawValue)-scene.png" }

    /// What it says while it flies around the logo: a word, no more.
    public var words: [String] {
        let shared = ["Wheee!", "Boop!", "Nyoom!", "Snack?", "Yay!", "Zoom!", "Boing!", "Hehe!", "Naptime?", "Tadaa!", "Psst!", "Again!", "Fluffy!", "Oops!"]
        switch self {
        case .panda: return shared + ["Bamboo?", "Munch!", "Roll!"]
        case .polarBear: return shared + ["Brrr!", "Snow!", "Fish?"]
        default: return shared + ["Purr…", "Mrrp?", "Meow!", "Prrrt!"]
        }
    }
}
