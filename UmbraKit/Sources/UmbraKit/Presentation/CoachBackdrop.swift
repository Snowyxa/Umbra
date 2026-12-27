import Foundation

/// What's behind the animal in the Coach button. Saved as a word, so a choice from a newer version never wipes your settings.
public enum CoachBackdrop: Hashable, Codable, Sendable {
    /// The place that belongs to the animal.
    case own
    /// A calm colour of the theme.
    case theme
    case scene(Scene)
    /// Your own colour, 0xRRGGBB.
    case color(UInt32)

    /// Drawn by design/companions/scenes.py.
    public enum Scene: String, CaseIterable, Identifiable, Sendable {
        // The calm ones first.
        case night, mist, dawn
        case snow, leaves, moon, bubbles, sunset, bamboo, aurora, blossom

        public var id: String { rawValue }
        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

        public var file: String {
            switch self {
            case .night, .mist, .dawn, .blossom: return "backdrop-\(rawValue).png"
            case .snow: return CoachAnimal.ice.sceneFile
            case .leaves: return CoachAnimal.matcha.sceneFile
            case .moon: return CoachAnimal.eclipse.sceneFile
            case .bubbles: return CoachAnimal.pearl.sceneFile
            case .sunset: return CoachAnimal.ginger.sceneFile
            case .bamboo: return CoachAnimal.panda.sceneFile
            case .aurora: return CoachAnimal.polarBear.sceneFile
            }
        }
    }

    /// Everything you can tap in Settings. Your own colour has its own button.
    public static let choices: [CoachBackdrop] = [.own, .theme] + Scene.allCases.map(CoachBackdrop.scene)

    public var title: String {
        switch self {
        case .own: return "Its own"
        case .theme: return "Theme"
        case .scene(let scene): return scene.title
        case .color: return "Your colour"
        }
    }

    /// The picture to draw, or nil for a plain colour.
    public func file(for animal: CoachAnimal) -> String? {
        switch self {
        case .own: return animal.sceneFile
        case .scene(let scene): return scene.file
        case .theme, .color: return nil
        }
    }

    /// "own", "theme", "scene:night" or "color:1A2B3C".
    public var word: String {
        switch self {
        case .own: return "own"
        case .theme: return "theme"
        case .scene(let scene): return "scene:\(scene.rawValue)"
        case .color(let hex):
            let digits = String(hex & 0xFFFFFF, radix: 16, uppercase: true)
            return "color:" + String(repeating: "0", count: 6 - digits.count) + digits
        }
    }

    public init?(word: String) {
        let parts = word.split(separator: ":", maxSplits: 1).map(String.init)
        switch (parts.first, parts.count) {
        case ("own", 1): self = .own
        case ("theme", 1): self = .theme
        case ("scene", 2):
            guard let scene = Scene(rawValue: parts[1]) else { return nil }
            self = .scene(scene)
        case ("color", 2):
            guard parts[1].count == 6, let hex = UInt32(parts[1], radix: 16) else { return nil }
            self = .color(hex)
        default: return nil
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let backdrop = CoachBackdrop(word: try container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown backdrop")
        }
        self = backdrop
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(word)
    }
}
