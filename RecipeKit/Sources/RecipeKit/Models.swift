import Foundation

/// Where a recipe came from.
public enum RecipePlatform: String, Codable, CaseIterable, Hashable, Sendable {
    case instagram, tiktok, youtube, facebook, web, manual

    /// A short name for the source, like "Instagram".
    public var title: String {
        switch self {
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        case .youtube: return "YouTube"
        case .facebook: return "Facebook"
        case .web: return "Website"
        case .manual: return "Added by you"
        }
    }
}

/// A folder you make yourself in the Kitchen, like "Weeknight" or "Drinks".
public struct RecipeFolder: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }

    /// Trims the name; nil when nothing is left.
    public static func clean(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(30))
    }
}

/// A rough kind of dish, guessed from the title. Only used for the placeholder icon, not for folders.
public enum RecipeCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case mains, breakfast, desserts, snacks, drinks, sides, salads, soups, baking, other

    public var title: String {
        switch self {
        case .mains: return "Mains"
        case .breakfast: return "Breakfast"
        case .desserts: return "Desserts"
        case .snacks: return "Snacks"
        case .drinks: return "Drinks"
        case .sides: return "Sides"
        case .salads: return "Salads"
        case .soups: return "Soups"
        case .baking: return "Baking"
        case .other: return "Other"
        }
    }

    /// An SF Symbol for the folder.
    public var symbol: String {
        switch self {
        case .mains: return "fork.knife"
        case .breakfast: return "sunrise"
        case .desserts: return "birthday.cake"
        case .snacks: return "carrot"
        case .drinks: return "cup.and.saucer"
        case .sides: return "leaf"
        case .salads: return "leaf.circle"
        case .soups: return "takeoutbag.and.cup.and.straw"
        case .baking: return "oven"
        case .other: return "square.grid.2x2"
        }
    }
}

/// One ingredient line, split into amount, unit and name.
public struct Ingredient: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: UUID
    /// The amount, e.g. 1.5 for "1 1/2 cups". Nil for "salt to taste".
    public var quantity: Double?
    /// The upper end of a range, e.g. 3 for "2-3 cloves".
    public var quantityHigh: Double?
    public var unit: IngredientUnit?
    /// What it is, e.g. "chicken breasts".
    public var name: String
    /// Extra words, e.g. "softened" or "to taste".
    public var note: String?
    /// The line as it was written.
    public var original: String
    /// What it's called in a Dutch-speaking supermarket, e.g. "lente-uitjes". Filled in by the on-device AI.
    public var dutchName: String?

    public init(id: UUID = UUID(), quantity: Double? = nil, quantityHigh: Double? = nil, unit: IngredientUnit? = nil,
                name: String, note: String? = nil, original: String = "", dutchName: String? = nil) {
        self.id = id
        self.quantity = quantity
        self.quantityHigh = quantityHigh
        self.unit = unit
        self.name = name
        self.note = note
        self.original = original.isEmpty ? name : original
        self.dutchName = dutchName
    }
}

/// A group of ingredients, e.g. "For the sauce". The first group often has no title.
public struct IngredientSection: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String?
    public var items: [Ingredient]

    public init(id: UUID = UUID(), title: String? = nil, items: [Ingredient]) {
        self.id = id
        self.title = title
        self.items = items
    }
}

/// A saved recipe.
public struct Recipe: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var title: String
    /// The post or page it came from.
    public var sourceURL: String?
    public var platform: RecipePlatform
    public var creatorName: String
    /// Without the "@".
    public var creatorHandle: String
    /// File name of the downloaded avatar, in the app's image folder.
    public var creatorAvatarFile: String?
    /// File name of the downloaded photo, in the app's image folder.
    public var imageFile: String?
    /// The caption or description it was read from.
    public var caption: String
    public var servings: Int
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var sections: [IngredientSection]
    public var steps: [String]
    public var category: RecipeCategory
    /// The folder you put it in. Nil means it only shows under All.
    public var folderID: UUID?
    public var savedAt: Date
    public var isFavorite: Bool
    /// You typed this name yourself, so Umbra never changes it.
    public var isNamedByYou: Bool?

    public init(id: UUID = UUID(), title: String, sourceURL: String? = nil, platform: RecipePlatform = .manual,
                creatorName: String = "", creatorHandle: String = "", creatorAvatarFile: String? = nil,
                imageFile: String? = nil, caption: String = "", servings: Int = 2, prepMinutes: Int? = nil,
                cookMinutes: Int? = nil, sections: [IngredientSection] = [], steps: [String] = [],
                category: RecipeCategory = .other, folderID: UUID? = nil, savedAt: Date = Date(), isFavorite: Bool = false) {
        self.id = id
        self.title = title
        self.sourceURL = sourceURL
        self.platform = platform
        self.creatorName = creatorName
        self.creatorHandle = creatorHandle
        self.creatorAvatarFile = creatorAvatarFile
        self.imageFile = imageFile
        self.caption = caption
        self.servings = max(1, servings)
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.sections = sections
        self.steps = steps
        self.category = category
        self.folderID = folderID
        self.savedAt = savedAt
        self.isFavorite = isFavorite
    }

    /// True when some ingredient still has no Dutch name.
    public var needsDutchNames: Bool { ingredients.contains { $0.dutchName == nil } }

    /// The recipe with Dutch names filled in, matched by ingredient ID. Unknown IDs are ignored.
    public func withDutchNames(_ names: [UUID: String]) -> Recipe {
        var copy = self
        copy.sections = sections.map { section in
            var s = section
            s.items = section.items.map { item in
                var i = item
                if let name = names[item.id] { i.dutchName = name }
                return i
            }
            return s
        }
        return copy
    }

    /// Every ingredient, across all sections.
    public var ingredients: [Ingredient] { sections.flatMap(\.items) }

    /// Same as `ingredients`.
    public var allIngredients: [Ingredient] { ingredients }

    /// Prep plus cook time, when either is known.
    public var totalMinutes: Int? {
        if prepMinutes == nil && cookMinutes == nil { return nil }
        return (prepMinutes ?? 0) + (cookMinutes ?? 0)
    }

    /// "@handle", or the creator's name when there's no handle.
    public var creatorLabel: String {
        if !creatorHandle.isEmpty { return "@" + creatorHandle }
        return creatorName
    }

    /// The same recipe for another number of servings, with every amount multiplied.
    public func scaled(to newServings: Int) -> Recipe {
        let target = max(1, newServings)
        let factor = Double(target) / Double(max(1, servings))
        var copy = self
        copy.servings = target
        copy.sections = sections.map { section in
            var s = section
            s.items = section.items.map { $0.scaled(by: factor) }
            return s
        }
        return copy
    }
}

extension Ingredient {
    /// This ingredient with its amounts multiplied.
    public func scaled(by factor: Double) -> Ingredient {
        var copy = self
        copy.quantity = quantity.map { $0 * factor }
        copy.quantityHigh = quantityHigh.map { $0 * factor }
        return copy
    }
}
