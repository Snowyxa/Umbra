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
    private(set) var folders: [RecipeFolder] = []
    var importing = false
    var importError: String?
    @ObservationIgnored private var improving = false
    /// Recipes getting Dutch names right now, so the recipe page can show it's busy.
    private(set) var namingInDutch: Set<Recipe.ID> = []
    /// Tried this session already (so a recipe the AI can't do isn't retried in a loop).
    @ObservationIgnored private var dutchTried: Set<Recipe.ID> = []

    @ObservationIgnored let file: RecipeFile
    @ObservationIgnored private let calendar: Calendar

    init(isUITesting: Bool, calendar: Calendar) {
        self.calendar = calendar
        if isUITesting {
            file = RecipeFile(folder: FileManager.default.temporaryDirectory.appendingPathComponent("Kitchen-UITests"))
            file.eraseAll()
            let breakfast = RecipeFolder(name: "Breakfast")
            file.updateFolders { $0 = [breakfast] }
            file.updateRecipes { all in
                all = SampleRecipes.all
                for index in all.indices where all[index].category == .breakfast { all[index].folderID = breakfast.id }
            }
        } else {
            file = .shared
        }
        reload()
    }

    /// Picks up anything the Share extension saved while the app was closed.
    func reload() {
        let loaded = file.recipes().sorted { $0.savedAt > $1.savedAt }
        if loaded != recipes { recipes = loaded }
        let loadedFolders = RecipeBox.ordered(file.folders())
        if loadedFolders != folders { folders = loadedFolders }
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
        let importer = RecipeImporter(file: file)
        do {
            let recipe = try await importer.importRecipe(from: text)
            reload()
            // Shown right away; the AI tidies it up in the background.
            Task { await improveRecipes() }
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
        // New ingredient lines need new Dutch names.
        dutchTried.remove(recipe.id)
        await addDutchNames(recipe.id)
    }

    /// New recipes are saved instantly with the built-in parser. When the on-device AI is there,
    /// it reads each one once more in the background. Without AI, only empty recipes get a second try.
    func improveRecipes() async {
        guard !improving else { return }
        improving = true
        defer { improving = false }
        let key = "umbra.kitchen.reread"
        let hasAI = RecipeAI.refiner != nil
        var done = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let waiting = recipes.filter { recipe in
            !recipe.caption.isEmpty && !done.contains(recipe.id.uuidString) && (hasAI || recipe.allIngredients.isEmpty)
        }
        for recipe in waiting {
            await reread(recipe)
            done.insert(recipe.id.uuidString)
            UserDefaults.standard.set(Array(done), forKey: key)
        }
        // Then Dutch shop names for every recipe that doesn't have them yet.
        for recipe in recipes where recipe.needsDutchNames { await addDutchNames(recipe.id) }
    }

    // MARK: Dutch names

    /// Whether the AI already had a go at this recipe's Dutch names this session.
    func triedDutch(_ id: Recipe.ID) -> Bool { dutchTried.contains(id) }

    /// Asks the on-device AI for the Dutch shop name of every ingredient and saves them with the recipe.
    /// Does nothing without the AI; the recipe page then uses Apple's translator.
    func addDutchNames(_ id: Recipe.ID) async {
        guard let namer = RecipeAI.dutchNamer, let recipe = recipe(id: id), recipe.needsDutchNames,
              !dutchTried.contains(id), !namingInDutch.contains(id) else { return }
        dutchTried.insert(id)
        namingInDutch.insert(id)
        defer { namingInDutch.remove(id) }
        let names = await namer(recipe)
        guard !names.isEmpty, let latest = self.recipe(id: id) else { return }
        update(latest.withDutchNames(names))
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

    /// Puts a recipe in a folder, or takes it out with nil.
    func move(_ id: Recipe.ID, to folder: RecipeFolder.ID?) {
        guard var changed = recipe(id: id), changed.folderID != folder else { return }
        changed.folderID = folder
        update(changed)
    }

    // MARK: Folders

    @discardableResult
    func addFolder(named name: String) -> RecipeFolder? {
        guard let clean = RecipeFolder.clean(name) else { return nil }
        if let existing = folders.first(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) { return existing }
        let folder = RecipeFolder(name: clean)
        file.updateFolders { $0.append(folder) }
        reload()
        return folder
    }

    func rename(_ folder: RecipeFolder, to name: String) {
        guard let clean = RecipeFolder.clean(name) else { return }
        file.updateFolders { all in
            if let index = all.firstIndex(where: { $0.id == folder.id }) { all[index].name = clean }
        }
        reload()
    }

    /// Deletes the folder. Its recipes stay, under All.
    func delete(_ folder: RecipeFolder) {
        file.updateRecipes { all in
            for index in all.indices where all[index].folderID == folder.id { all[index].folderID = nil }
        }
        file.updateFolders { $0.removeAll { $0.id == folder.id } }
        reload()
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
