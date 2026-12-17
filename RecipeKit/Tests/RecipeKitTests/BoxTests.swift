import XCTest
@testable import RecipeKit

final class HighlighterTests: XCTestCase {
    func items(_ lines: [String]) -> [Ingredient] { lines.compactMap { IngredientParser.parse($0) } }

    func highlighted(_ segments: [TextSegment]) -> [String] {
        segments.filter(\.isIngredient).map(\.text)
    }

    func testMainWordsAndPlurals() {
        let list = items(["2 chicken breasts", "1 large onion, diced", "2 carrots", "3 cloves garlic"])
        let segments = Highlighter.segments(step: "Sauté the onions and carrots, then add the garlic and chicken.", ingredients: list)
        XCTAssertEqual(highlighted(segments), ["onions", "carrots", "garlic", "chicken"])
    }

    func testJoiningSegmentsGivesTheStepBack() {
        let step = "Stir in the tomato paste and a little butter."
        let segments = Highlighter.segments(step: step, ingredients: items(["2 tbsp tomato paste", "20g butter"]))
        XCTAssertEqual(segments.map(\.text).joined(), step)
    }

    func testLongestPhraseWins() {
        let segments = Highlighter.segments(step: "Add the tomato paste and the tomatoes.",
                                            ingredients: items(["2 tbsp tomato paste", "4 tomatoes"]))
        XCTAssertEqual(highlighted(segments), ["tomato paste", "tomatoes"])
    }

    func testWholeWordsOnly() {
        let segments = Highlighter.segments(step: "Use oiled hands to shape the dough.", ingredients: items(["1 tbsp oil"]))
        XCTAssertTrue(highlighted(segments).isEmpty)
    }

    func testCaseInsensitiveAndBerries() {
        let segments = Highlighter.segments(step: "Top with Berries and honey.", ingredients: items(["1 cup mixed berries", "1 tbsp honey"]))
        XCTAssertEqual(highlighted(segments), ["Berries", "honey"])
    }

    func testStopWordsAreNotHighlighted() {
        let segments = Highlighter.segments(step: "Use fresh herbs and chopped nuts.", ingredients: items(["fresh basil", "50g chopped walnuts"]))
        XCTAssertTrue(highlighted(segments).isEmpty)
    }

    func testNoIngredients() {
        let segments = Highlighter.segments(step: "Rest for 5 minutes.", ingredients: [])
        XCTAssertEqual(segments, [TextSegment(text: "Rest for 5 minutes.", isIngredient: false)])
    }

    func testSingular() {
        XCTAssertEqual(Highlighter.singular("tomatoes"), "tomato")
        XCTAssertEqual(Highlighter.singular("berries"), "berry")
        XCTAssertEqual(Highlighter.singular("onions"), "onion")
        XCTAssertEqual(Highlighter.singular("peaches"), "peach")
        XCTAssertEqual(Highlighter.singular("glass"), "glass")
    }
}

final class RecipeBoxTests: XCTestCase {
    func recipe(_ title: String, _ creator: String, _ category: RecipeCategory, _ days: Double, ingredients: [String] = []) -> Recipe {
        Recipe(title: title, creatorName: creator, creatorHandle: creator.lowercased(),
               sections: [IngredientSection(items: ingredients.compactMap { IngredientParser.parse($0) })],
               category: category, savedAt: Date(timeIntervalSinceReferenceDate: days * 86_400))
    }

    lazy var box: [Recipe] = [
        recipe("Crème brûlée", "Patisserie", .desserts, 1),
        recipe("Chicken katsu curry", "Fire Kitchen", .mains, 3, ingredients: ["2 chicken breasts", "1 cup panko"]),
        recipe("Banana bread", "Home Baker", .baking, 2, ingredients: ["3 bananas"]),
        recipe("Green smoothie", "Fire Kitchen", .drinks, 4)
    ]

    func testEmptyQueryIsNewestFirst() {
        XCTAssertEqual(RecipeBox.search(box, query: "  ").map(\.title), ["Green smoothie", "Chicken katsu curry", "Banana bread", "Crème brûlée"])
    }

    func testSearchByTitleIgnoringAccents() {
        XCTAssertEqual(RecipeBox.search(box, query: "creme BRULEE").map(\.title), ["Crème brûlée"])
    }

    func testSearchByCreatorAndIngredient() {
        XCTAssertEqual(RecipeBox.search(box, query: "fire kitchen").count, 2)
        XCTAssertEqual(RecipeBox.search(box, query: "panko").map(\.title), ["Chicken katsu curry"])
        XCTAssertEqual(RecipeBox.search(box, query: "bananas").map(\.title), ["Banana bread"])
    }

    func testEveryWordMustMatch() {
        XCTAssertTrue(RecipeBox.search(box, query: "chicken smoothie").isEmpty)
    }

    func testCategoriesInFixedOrder() {
        XCTAssertEqual(RecipeBox.categories(in: box), [.mains, .desserts, .drinks, .baking])
        XCTAssertEqual(RecipeBox.categories(in: []), [])
    }

    func testGroups() {
        let groups = RecipeBox.groups(box)
        XCTAssertEqual(groups.map { $0.category }, [.mains, .desserts, .drinks, .baking])
        XCTAssertEqual(groups.first?.recipes.map(\.title), ["Chicken katsu curry"])
    }
}

final class MealAndBuilderTests: XCTestCase {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Brussels")!
        return c
    }()

    func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    func testEntriesOnADay() {
        let entries = [
            MealEntry(recipeID: nil, title: "Late dinner", imageFile: nil, eatenAt: date(16, 21), servings: 1),
            MealEntry(recipeID: UUID(), title: "Oats", imageFile: "oats.jpg", eatenAt: date(16, 8), servings: 1),
            MealEntry(recipeID: nil, title: "Yesterday", imageFile: nil, eatenAt: date(15, 12), servings: 2)
        ]
        XCTAssertEqual(MealEntry.entries(entries, on: date(16, 12), calendar: calendar).map(\.title), ["Oats", "Late dinner"])
        XCTAssertTrue(MealEntry.entries(entries, on: date(17, 12), calendar: calendar).isEmpty)
    }

    func testMealNames() {
        XCTAssertEqual(MealEntry(recipeID: nil, title: "a", imageFile: nil, eatenAt: date(16, 8), servings: 1).mealName(calendar: calendar), "Breakfast")
        XCTAssertEqual(MealEntry(recipeID: nil, title: "a", imageFile: nil, eatenAt: date(16, 13), servings: 1).mealName(calendar: calendar), "Lunch")
        XCTAssertEqual(MealEntry(recipeID: nil, title: "a", imageFile: nil, eatenAt: date(16, 19), servings: 1).mealName(calendar: calendar), "Dinner")
        XCTAssertEqual(MealEntry(recipeID: nil, title: "a", imageFile: nil, eatenAt: date(16, 16), servings: 1).mealName(calendar: calendar), "Snack")
    }

    func testMealEntryCodable() throws {
        let entry = MealEntry(recipeID: UUID(), title: "Curry", imageFile: "c.jpg", eatenAt: date(16, 19), servings: 1.5)
        let back = try JSONDecoder().decode(MealEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertEqual(back, entry)
    }

    func testBuilderFillsEverything() {
        let draft = CaptionParser.parse("""
        Chicken katsu curry
        Serves 3
        Ingredients
        2 chicken breasts
        1 cup panko
        Method
        1. Bread the chicken.
        2. Fry until golden.
        """)
        let recipe = RecipeBuilder.make(from: draft, caption: "caption", sourceURL: "https://www.instagram.com/reel/X/",
                                        platform: .instagram, creatorName: "", creatorHandle: "@fire.kitchen",
                                        imageFile: "x.jpg", creatorAvatarFile: nil)
        XCTAssertEqual(recipe.title, "Chicken katsu curry")
        XCTAssertEqual(recipe.servings, 3)
        XCTAssertEqual(recipe.creatorHandle, "fire.kitchen")
        XCTAssertEqual(recipe.creatorName, "fire.kitchen")
        XCTAssertEqual(recipe.category, .mains)
        XCTAssertEqual(recipe.platform, .instagram)
        XCTAssertEqual(recipe.imageFile, "x.jpg")
        XCTAssertEqual(recipe.allIngredients.count, 2)
        XCTAssertEqual(recipe.steps.count, 2)
    }

    func testBuilderDefaults() {
        let recipe = RecipeBuilder.make(from: RecipeDraft(title: "  "), caption: "", sourceURL: nil, platform: .web,
                                        creatorName: "Site", creatorHandle: "site.example", imageFile: nil, creatorAvatarFile: nil)
        XCTAssertEqual(recipe.title, "Untitled recipe")
        XCTAssertEqual(recipe.servings, 2)
        XCTAssertEqual(recipe.category, .other)
        XCTAssertTrue(recipe.sections.isEmpty)
    }

    func testPlatformAndCategoryTitles() {
        XCTAssertEqual(RecipePlatform.instagram.title, "Instagram")
        XCTAssertEqual(RecipeCategory.allCases.first, .mains)
        XCTAssertFalse(RecipeCategory.desserts.symbol.isEmpty)
    }

    // MARK: Your own folders

    func testFoldersFilterAndOrder() {
        let older = RecipeFolder(name: "Weeknight", createdAt: Date(timeIntervalSinceReferenceDate: 0))
        let newer = RecipeFolder(name: "Drinks", createdAt: Date(timeIntervalSinceReferenceDate: 100))
        XCTAssertEqual(RecipeBox.ordered([newer, older]).map(\.name), ["Weeknight", "Drinks"])
        var curry = recipe("Chicken katsu curry", "fire kitchen", .mains, 1)
        curry.folderID = older.id
        let bread = recipe("Banana bread", "baker", .baking, 2)
        XCTAssertEqual(RecipeBox.recipes([curry, bread], in: older).map(\.title), ["Chicken katsu curry"])
        XCTAssertTrue(RecipeBox.recipes([curry, bread], in: newer).isEmpty)
    }

    func testFolderNamesAreCleaned() {
        XCTAssertEqual(RecipeFolder.clean("  Meal prep \n"), "Meal prep")
        XCTAssertNil(RecipeFolder.clean("   "))
        XCTAssertEqual(RecipeFolder.clean(String(repeating: "a", count: 50))?.count, 30)
    }

    func testOldRecipesWithoutFolderStillLoad() throws {
        var saved = recipe("Banana bread", "baker", .baking, 2)
        saved.folderID = nil
        let data = try JSONEncoder().encode(saved)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        json.removeValue(forKey: "folderID")
        let old = try JSONSerialization.data(withJSONObject: json)
        let loaded = try JSONDecoder().decode(Recipe.self, from: old)
        XCTAssertNil(loaded.folderID)
        XCTAssertEqual(loaded.title, "Banana bread")
    }
}
