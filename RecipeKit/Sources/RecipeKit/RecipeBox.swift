import Foundation

/// Searching and sorting the saved recipes.
public enum RecipeBox {
    /// Recipes whose title, creator or ingredients contain every word of the query (case and accents ignored), newest first.
    public static func search(_ recipes: [Recipe], query: String) -> [Recipe] {
        let words = fold(query).split(separator: " ").map(String.init)
        let sorted = newestFirst(recipes)
        guard !words.isEmpty else { return sorted }
        return sorted.filter { recipe in
            // Also the Dutch names, the kind of dish and what the post itself said.
            let haystack = fold(([recipe.title, recipe.creatorName, recipe.creatorHandle, recipe.category.title, recipe.caption]
                + recipe.ingredients.flatMap { [$0.name, $0.dutchName ?? ""] }).joined(separator: " "))
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    /// Recipes in one of your folders.
    public static func recipes(_ recipes: [Recipe], in folder: RecipeFolder) -> [Recipe] {
        recipes.filter { $0.folderID == folder.id }
    }

    /// Folders in the order you made them.
    public static func ordered(_ folders: [RecipeFolder]) -> [RecipeFolder] {
        folders.sorted { $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.name < $1.name }
    }

    /// The folders that have at least one recipe, in the fixed order of `RecipeCategory.allCases`.
    public static func categories(in recipes: [Recipe]) -> [RecipeCategory] {
        let used = Set(recipes.map(\.category))
        return RecipeCategory.allCases.filter { used.contains($0) }
    }

    /// The recipes grouped by folder, folders in fixed order, recipes newest first.
    public static func groups(_ recipes: [Recipe]) -> [(category: RecipeCategory, recipes: [Recipe])] {
        let sorted = newestFirst(recipes)
        return categories(in: recipes).map { category in (category: category, recipes: sorted.filter { $0.category == category }) }
    }

    public static func newestFirst(_ recipes: [Recipe]) -> [Recipe] {
        recipes.sorted { $0.savedAt != $1.savedAt ? $0.savedAt > $1.savedAt : $0.title < $1.title }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}

/// A meal logged with "I ate this".
public struct MealEntry: Codable, Equatable, Identifiable, Hashable, Sendable {
    public var id: UUID
    /// The saved recipe it came from, if any.
    public var recipeID: UUID?
    public var title: String
    public var imageFile: String?
    public var eatenAt: Date
    public var servings: Double

    public init(id: UUID = UUID(), recipeID: UUID?, title: String, imageFile: String?, eatenAt: Date, servings: Double) {
        self.id = id
        self.recipeID = recipeID
        self.title = title
        self.imageFile = imageFile
        self.eatenAt = eatenAt
        self.servings = servings
    }

    /// The meals eaten on that calendar day, earliest first.
    public static func entries(_ entries: [MealEntry], on day: Date, calendar: Calendar) -> [MealEntry] {
        entries.filter { calendar.isDate($0.eatenAt, inSameDayAs: day) }.sorted { $0.eatenAt < $1.eatenAt }
    }

    /// "Breakfast", "Lunch", "Dinner" or "Snack" from the time it was eaten.
    public func mealName(calendar: Calendar) -> String {
        let hour = calendar.component(.hour, from: eatenAt)
        switch hour {
        case 5..<11: return "Breakfast"
        case 11..<15: return "Lunch"
        case 17..<22: return "Dinner"
        default: return "Snack"
        }
    }
}

/// Makes a saved recipe from a parsed draft and where it came from.
public enum RecipeBuilder {
    public static func make(from draft: RecipeDraft, caption: String, sourceURL: String?, platform: RecipePlatform,
                            creatorName: String, creatorHandle: String, imageFile: String?, creatorAvatarFile: String?,
                            savedAt: Date = Date()) -> Recipe {
        let handle = creatorHandle.hasPrefix("@") ? String(creatorHandle.dropFirst()) : creatorHandle
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let sections = draft.sections.filter { !$0.items.isEmpty }
        // Recipe websites name their dishes well; social posts often don't.
        let name = platform == .web && !title.isEmpty ? title
            : RecipeNamer.best(title: title.isEmpty ? "Untitled recipe" : title, caption: caption, ingredients: sections.flatMap(\.items))
        return Recipe(
            title: name,
            sourceURL: sourceURL,
            platform: platform,
            creatorName: creatorName.isEmpty ? handle : creatorName,
            creatorHandle: handle,
            creatorAvatarFile: creatorAvatarFile,
            imageFile: imageFile,
            caption: caption,
            servings: draft.servings ?? 2,
            prepMinutes: draft.prepMinutes,
            cookMinutes: draft.cookMinutes,
            sections: sections,
            steps: draft.steps.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            category: Categorizer.category(title: name, ingredients: sections.flatMap(\.items)),
            savedAt: savedAt
        )
    }
}
