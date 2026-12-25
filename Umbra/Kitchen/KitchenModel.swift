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
    private(set) var shopping: [ShoppingItem] = []
    /// The shops you go to, in your order.
    var shops: [Shop] {
        didSet { UserDefaults.standard.set(shops.map(\.rawValue), forKey: Self.shopsKey) }
    }
    private static let shopsKey = "umbra.kitchen.shops"
    var importing = false
    var importError: String?
    /// Shared links that aren't recipes yet: being read right now, or stuck with a reason.
    private(set) var incoming: [ShareInbox.Item] = []
    /// The link being read at this moment.
    private(set) var reading: ShareInbox.Item.ID?
    /// The last recipe that came in from the Share sheet, so the page can bring it into view.
    private(set) var lastArrived: Recipe.ID?
    @ObservationIgnored private var improving = false
    /// Recipes getting Dutch names right now, so the recipe page can show it's busy.
    private(set) var namingInDutch: Set<Recipe.ID> = []
    /// The Dutch names switch. When it's off, nothing is translated ahead of time: the AI would do that for nobody.
    @ObservationIgnored var wantsDutchNames = false
    /// The AI had a go at a name this session. It gives the same answer again, so it isn't asked at every opening.
    @ObservationIgnored private var nameTried: Set<Recipe.ID> = []
    /// Tried this session already (so a recipe the AI can't do isn't retried in a loop).
    @ObservationIgnored private var dutchTried: Set<Recipe.ID> = []

    @ObservationIgnored let file: RecipeFile
    @ObservationIgnored private let calendar: Calendar

    init(isUITesting: Bool, calendar: Calendar) {
        self.calendar = calendar
        let saved = UserDefaults.standard.stringArray(forKey: Self.shopsKey)?.compactMap(Shop.init(rawValue:)) ?? []
        shops = saved.isEmpty ? Shop.defaults : saved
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
            if SharedContainer.isShared { file.adopt(SharedContainer.privateFolder(named: "Kitchen")) }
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
        let loadedShopping = file.shopping()
        if loadedShopping != shopping { shopping = loadedShopping }
        let waiting = file.inbox.items()
        if waiting != incoming { incoming = waiting }
    }

    // MARK: From the Share sheet

    /// Turns every shared link that's waiting into a recipe. A link that fails stays on the page with the reason.
    func importShared() async {
        guard reading == nil else { return }
        reload()
        var tried = Set<ShareInbox.Item.ID>()
        while let item = incoming.first(where: { $0.isWaiting && !tried.contains($0.id) }) {
            tried.insert(item.id)
            await read(item)
        }
    }

    func retry(_ item: ShareInbox.Item) async {
        guard reading == nil else { return }
        await read(item)
        await improveRecipes()
    }

    func dismiss(_ item: ShareInbox.Item) {
        file.inbox.remove(item.id)
        reload()
    }

    /// A link handed over directly (umbra://save).
    func receive(_ link: String) {
        try? file.inbox.add(link)
        Task {
            await importShared()
            await improveRecipes()
        }
    }

    private func read(_ item: ShareInbox.Item) async {
        reading = item.id
        defer { reading = nil }
        // Counted before trying: a link that closes the app would otherwise do it again at every start.
        var item = item
        item.attempts += 1
        try? file.inbox.save(item)
        do {
            let recipe = try await RecipeImporter(file: file).importRecipe(from: item.text)
            file.inbox.remove(item.id)
            lastArrived = recipe.id
        } catch {
            item.problem = error.localizedDescription
            try? file.inbox.save(item)
            AppLog.error("Shared recipe failed (\(item.source)): \(error.localizedDescription)", "kitchen")
        }
        reload()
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
    /// Photos and creator stay as they are, and so does a title you typed yourself.
    func reread(_ recipe: Recipe) async {
        let caption = recipe.caption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !caption.isEmpty else { return }
        var draft = await RecipeAI.refiner?(caption)
        let aiTitle = draft.map { CaptionParser.cleanTitle($0.title) } ?? ""
        if draft == nil || draft?.isEmpty == true { draft = CaptionParser.parse(caption) }
        // The AI takes a while. Whatever you changed meanwhile (a heart, a folder, a name) stays.
        guard let draft, !draft.isEmpty, var changed = self.recipe(id: recipe.id) else { return }
        // The AI read the whole post, so its name says what the dish is.
        if (3...60).contains(aiTitle.count), changed.isNamedByYou != true, changed.platform != .web { changed.title = aiTitle }
        changed.sections = draft.sections
        changed.steps = draft.steps
        changed.servings = draft.servings ?? changed.servings
        changed.prepMinutes = draft.prepMinutes ?? changed.prepMinutes
        changed.cookMinutes = draft.cookMinutes ?? changed.cookMinutes
        update(changed)
        // New ingredient lines need new Dutch names.
        dutchTried.remove(recipe.id)
        if wantsDutchNames { await addDutchNames(recipe.id) }
    }

    /// New recipes are saved instantly with the built-in parser. When the on-device AI is there,
    /// it reads each one once more in the background. Without AI, only empty recipes get a second try.
    /// Not in Low Power Mode: the AI costs a lot of battery, and it can wait.
    func improveRecipes() async {
        guard !improving, !PowerSaver.shared.isOn else { return }
        improving = true
        defer { improving = false }
        let key = "umbra.kitchen.reread"
        let hasAI = RecipeAI.refiner != nil
        var done = Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
        let waiting = recipes.filter { recipe in
            !recipe.caption.isEmpty && !done.contains(recipe.id.uuidString) && (hasAI || recipe.ingredients.isEmpty)
        }
        for recipe in waiting {
            await reread(recipe)
            done.insert(recipe.id.uuidString)
            UserDefaults.standard.set(Array(done), forKey: key)
        }
        // Names that say nothing ("You NEED to try this") become the dish.
        for recipe in recipes where RecipeNamer.needsName(recipe) && !nameTried.contains(recipe.id) {
            nameTried.insert(recipe.id)
            let made = await RecipeAI.name(for: recipe)
            let better = made ?? RecipeNamer.best(title: recipe.title, caption: recipe.caption, ingredients: recipe.ingredients)
            guard better != recipe.title, var latest = self.recipe(id: recipe.id) else { continue }
            latest.title = better
            update(latest)
        }
        // Then Dutch shop names for every recipe that doesn't have them yet.
        guard wantsDutchNames else { return }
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

    func rename(_ recipe: Recipe, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, var changed = self.recipe(id: recipe.id) else { return }
        changed.title = String(clean.prefix(80))
        changed.isNamedByYou = true
        update(changed)
    }

    // MARK: Shopping list

    /// How many things are still to buy.
    var toBuy: Int { shopping.filter { !$0.done }.count }

    private func changeShopping(_ change: (inout [ShoppingItem]) -> Void) {
        file.updateShopping(change)
        reload()
    }

    /// The word on the shelf: the AI's Dutch name, then the built-in list, then Apple's translation.
    static func shopName(_ ingredient: Ingredient) -> String? {
        ingredient.dutchName ?? DutchNames.translate(ingredient.name) ?? DutchCache.names[ingredient.name.lowercased()]
    }

    func addToShopping(_ ingredients: [Ingredient], from recipe: Recipe) {
        let names = Dictionary(ingredients.compactMap { item in Self.shopName(item).map { (item.id, $0) } }, uniquingKeysWith: { first, _ in first })
        changeShopping { $0 = ShoppingList.adding(ingredients, from: recipe.title, to: $0) { names[$0.id] } }
    }

    func addToShopping(typed text: String) { changeShopping { $0 = ShoppingList.adding(typed: text, to: $0) } }

    func toggleBought(_ id: ShoppingItem.ID) {
        changeShopping { list in
            if let index = list.firstIndex(where: { $0.id == id }) { list[index].done.toggle() }
        }
    }

    func removeFromShopping(_ id: ShoppingItem.ID) { changeShopping { $0.removeAll { $0.id == id } } }

    func clearBought() { changeShopping { $0.removeAll(where: \.done) } }

    func toggleShop(_ shop: Shop) {
        if shops.contains(shop) {
            if shops.count > 1 { shops.removeAll { $0 == shop } }
        } else {
            shops.append(shop)
        }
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
        MealEntry.entries(meals, on: day, calendar: calendar)
    }

    func ateToday(_ recipe: Recipe) -> Bool {
        meals(on: Date()).contains { $0.recipeID == recipe.id }
    }
}
