import Foundation
import Observation
import RecipeKit

/// Everything the Kitchen tab shows: saved recipes and the meals you ate.
/// Files live in the shared folder, so recipes saved from the Share sheet show up here.
@MainActor
@Observable
final class KitchenModel {
    private(set) var recipes: [Recipe] = []
    private(set) var meals: [MealEntry] = []
    var importing = false
    var importError: String?

    @ObservationIgnored let file: RecipeFile
    @ObservationIgnored private let calendar: Calendar

    init(isUITesting: Bool, calendar: Calendar) {
        self.calendar = calendar
        if isUITesting {
            file = RecipeFile(folder: FileManager.default.temporaryDirectory.appendingPathComponent("Kitchen-UITests"))
            file.eraseAll()
            file.updateRecipes { $0 = SampleRecipes.all }
        } else {
            file = .shared
        }
        reload()
    }

    /// Picks up anything the Share extension saved while the app was closed.
    func reload() {
        let loaded = file.recipes().sorted { $0.savedAt > $1.savedAt }
        if loaded != recipes { recipes = loaded }
        let loadedMeals = file.meals()
        if loadedMeals != meals { meals = loadedMeals }
    }

    func recipe(id: Recipe.ID) -> Recipe? { recipes.first { $0.id == id } }

    func imageURL(_ name: String?) -> URL? { name.map(file.imageURL) }

    // MARK: Saving

    /// Saves the recipe behind a pasted link. Returns it so the caller can open it.
    @discardableResult
    func importLink(_ text: String) async -> Recipe? {
        importing = true
        importError = nil
        defer { importing = false }
        let importer = RecipeImporter(file: file, refine: RecipeAI.refiner)
        do {
            let recipe = try await importer.importRecipe(from: text)
            reload()
            return recipe
        } catch {
            importError = error.localizedDescription
            return nil
        }
    }

    // MARK: Reading a caption again

    /// Reads the saved caption again (with on-device AI when it's there) and replaces the ingredients and steps.
    /// Photos, creator and title stay as they are.
    func reread(_ recipe: Recipe) async {
        let caption = recipe.caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !caption.isEmpty else { return }
        var draft = await RecipeAI.refiner?(caption)
        if draft == nil || draft?.isEmpty == true { draft = CaptionParser.parse(caption) }
        guard let draft, !draft.isEmpty else { return }
        var changed = recipe
        changed.sections = draft.sections
        changed.steps = draft.steps
        changed.servings = draft.servings ?? recipe.servings
        changed.prepMinutes = draft.prepMinutes ?? recipe.prepMinutes
        changed.cookMinutes = draft.cookMinutes ?? recipe.cookMinutes
        update(changed)
    }

    /// Recipes saved without ingredients (an older parser, or the AI wasn't ready yet) get one more try.
    func fixEmptyRecipes() async {
        let tried = Set(UserDefaults.standard.stringArray(forKey: "umbra.kitchen.reread") ?? [])
        let empty = recipes.filter { $0.allIngredients.isEmpty && !$0.caption.isEmpty && !tried.contains($0.id.uuidString) }
        guard !empty.isEmpty else { return }
        UserDefaults.standard.set(Array(tried.union(empty.map(\.id.uuidString))), forKey: "umbra.kitchen.reread")
        for recipe in empty { await reread(recipe) }
    }

    // MARK: Changing

    func update(_ recipe: Recipe) {
        file.updateRecipes { all in
            if let index = all.firstIndex(where: { $0.id == recipe.id }) { all[index] = recipe }
        }
        reload()
    }

    func toggleFavorite(_ recipe: Recipe) {
        var changed = recipe
        changed.isFavorite.toggle()
        update(changed)
    }

    func move(_ recipe: Recipe, to category: RecipeCategory) {
        var changed = recipe
        changed.category = category
        update(changed)
    }

    func delete(_ recipe: Recipe) {
        file.removeImages(of: recipe)
        file.updateRecipes { $0.removeAll { $0.id == recipe.id } }
        reload()
    }

    // MARK: Meals ("I ate this")

    func logMeal(_ recipe: Recipe, servings: Double = 1, at date: Date = Date()) {
        let entry = MealEntry(recipeID: recipe.id, title: recipe.title, imageFile: recipe.imageFile, eatenAt: date, servings: servings)
        file.updateMeals { $0.append(entry) }
        reload()
    }

    func removeMeal(_ meal: MealEntry) {
        file.updateMeals { $0.removeAll { $0.id == meal.id } }
        reload()
    }

    func meals(on day: Date) -> [MealEntry] {
        MealEntry.entries(meals, on: day, calendar: calendar).sorted { $0.eatenAt < $1.eatenAt }
    }

    func ateToday(_ recipe: Recipe) -> Bool {
        meals(on: Date()).contains { $0.recipeID == recipe.id }
    }
}
