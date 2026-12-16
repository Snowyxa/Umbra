import XCTest
@testable import RecipeKit

/// Captions here are made up for the tests, written the way food creators often lay them out.
final class CaptionParserTests: XCTestCase {
    let headed = """
    Crispy Lemon Chicken Bowls 🍋🔥 Dinner in 30 minutes!

    Serves 4 | Prep 10 min | Cook 20 min

    Ingredients:
    - 4 chicken thighs
    - 1 cup rice
    - 2 tbsp soy sauce
    - 1 lemon, zested

    For the sauce:
    - 3 tbsp greek yogurt
    - 1 clove garlic, grated
    - salt to taste

    Method:
    1. Cook the rice according to the packet.
    2. Fry the chicken in a hot pan until golden, about 8 minutes per side.
    3. Mix the yogurt, garlic and lemon zest for the sauce.
    4. Slice the chicken and serve over rice with the sauce.

    Save this for later and follow for more easy dinners!
    #dinner #mealprep #chicken
    """

    func testHeadedCaptionTitle() {
        XCTAssertEqual(CaptionParser.parse(headed).title, "Crispy Lemon Chicken Bowls")
    }

    func testHeadedCaptionServingsAndTimes() {
        let draft = CaptionParser.parse(headed)
        XCTAssertEqual(draft.servings, 4)
        XCTAssertEqual(draft.prepMinutes, 10)
        XCTAssertEqual(draft.cookMinutes, 20)
    }

    func testHeadedCaptionSections() {
        let draft = CaptionParser.parse(headed)
        XCTAssertEqual(draft.sections.count, 2)
        XCTAssertNil(draft.sections[0].title)
        XCTAssertEqual(draft.sections[0].items.map(\.name), ["chicken thighs", "rice", "soy sauce", "lemon"])
        XCTAssertEqual(draft.sections[1].title, "For the sauce")
        XCTAssertEqual(draft.sections[1].items.count, 3)
        XCTAssertEqual(draft.ingredientCount, 7)
    }

    func testHeadedCaptionSteps() {
        let draft = CaptionParser.parse(headed)
        XCTAssertEqual(draft.steps.count, 4, "\(draft.steps)")
        XCTAssertEqual(draft.steps.first, "Cook the rice according to the packet.")
        XCTAssertFalse(draft.steps.contains { $0.lowercased().contains("follow") })
        XCTAssertFalse(draft.isEmpty)
    }

    func testNoHeadersUsesAmountsAndSentences() {
        let caption = """
        Easy peanut noodles 🥜
        200g noodles
        3 tbsp peanut butter
        2 tbsp soy sauce
        1 tsp chili oil
        Boil the noodles and keep a splash of the cooking water.
        Whisk the peanut butter, soy sauce and chili oil with the water, then toss everything together.
        """
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.title, "Easy peanut noodles")
        XCTAssertEqual(draft.ingredientCount, 4)
        XCTAssertEqual(draft.steps.count, 2)
    }

    func testDutchCaption() {
        let caption = """
        Romige pasta met spinazie
        Voor 2 personen

        Ingrediënten:
        • 200 gram pasta
        • 2 el roomkaas
        • 2 teentjes knoflook
        • 1 handje spinazie

        Bereiding:
        Kook de pasta. Fruit de knoflook in een pan, voeg de roomkaas en spinazie toe en meng met de pasta.
        """
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.title, "Romige pasta met spinazie")
        XCTAssertEqual(draft.servings, 2)
        XCTAssertEqual(draft.ingredientCount, 4)
        XCTAssertEqual(draft.sections.first?.items.first?.unit, .gram)
        XCTAssertEqual(draft.sections.first?.items[2].unit, .clove)
        XCTAssertEqual(draft.steps.count, 1)
    }

    func testStepPrefixesAndEmojiNumbers() {
        let caption = """
        Berry Overnight Oats
        Ingredients
        1/2 cup oats
        1/2 cup milk
        Step 1: Stir the oats and milk in a jar.
        Step 2: Leave in the fridge overnight.
        3️⃣ Top with berries.
        """
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.ingredientCount, 2)
        XCTAssertEqual(draft.steps, ["Stir the oats and milk in a jar.", "Leave in the fridge overnight.", "Top with berries."])
    }

    func testInlineIngredientList() {
        let caption = "Quick hummus\nIngredients: 1 can chickpeas, 2 tbsp tahini, 1 lemon\nInstructions: Blend everything until smooth."
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.ingredientCount, 3)
        XCTAssertEqual(draft.steps, ["Blend everything until smooth."])
    }

    func testLongParagraphSplitsIntoSentences() {
        let caption = """
        Tomato soup
        Ingredients
        1 kg tomatoes
        1 onion
        Method
        Roast the tomatoes and the onion at 200°C for 30 minutes until soft and a little charred. Blend everything with a cup of stock until smooth. Season well and serve hot with toasted bread on the side for dipping.
        """
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.steps.count, 3)
        XCTAssertTrue(draft.steps[0].hasPrefix("Roast"))
    }

    func testHashtagsAndMentionsLeaveTitle() {
        XCTAssertEqual(CaptionParser.cleanTitle("🍝 Garlic butter pasta @chefsam #pasta #easy"), "Garlic butter pasta")
    }

    func testLongTitleIsCut() {
        let long = "This is the creamiest and most comforting mushroom risotto you will ever make at home on a weeknight"
        let title = CaptionParser.parse(long).title
        XCTAssertLessThanOrEqual(title.count, 60)
        XCTAssertTrue(title.hasPrefix("This is the creamiest"))
    }

    func testEmptyCaption() {
        let draft = CaptionParser.parse("")
        XCTAssertEqual(draft.title, "Untitled recipe")
        XCTAssertTrue(draft.isEmpty)
    }

    func testServingsVariants() {
        XCTAssertEqual(CaptionParser.findServings(in: "Makes 12 cookies"), 12)
        XCTAssertEqual(CaptionParser.findServings(in: "6 servings"), 6)
        XCTAssertEqual(CaptionParser.findServings(in: "Dinner for 3 people"), 3)
        XCTAssertEqual(CaptionParser.findServings(in: "voor 4 personen"), 4)
        XCTAssertNil(CaptionParser.findServings(in: "Bake for 20 minutes"))
    }

    func testTimeVariants() {
        XCTAssertEqual(CaptionParser.findTimes(in: "Prep time: 15 minutes").prep, 15)
        XCTAssertEqual(CaptionParser.findTimes(in: "Cook 1 hour 20 min").cook, 80)
        XCTAssertEqual(CaptionParser.findTimes(in: "Bake 1.5 hours").cook, 90)
        XCTAssertNil(CaptionParser.findTimes(in: "So good").prep)
    }

    func testNumberedStep() {
        XCTAssertEqual(CaptionParser.numberedStep("2) Bake it")?.1, "Bake it")
        XCTAssertEqual(CaptionParser.numberedStep("Stap 3: Serveer")?.0, 3)
        XCTAssertNil(CaptionParser.numberedStep("200g flour"))
    }
}

final class CategorizerTests: XCTestCase {
    func ingredients(_ lines: [String]) -> [Ingredient] { lines.compactMap(IngredientParser.parse) }

    func testCategories() {
        XCTAssertEqual(Categorizer.category(title: "Chicken Katsu Curry", ingredients: []), .mains)
        XCTAssertEqual(Categorizer.category(title: "Fudgy brownies", ingredients: []), .desserts)
        XCTAssertEqual(Categorizer.category(title: "Fluffy protein pancakes", ingredients: []), .breakfast)
        XCTAssertEqual(Categorizer.category(title: "Iced matcha latte", ingredients: []), .drinks)
        XCTAssertEqual(Categorizer.category(title: "Moist banana bread", ingredients: []), .baking)
        XCTAssertEqual(Categorizer.category(title: "Roasted tomato soup", ingredients: []), .soups)
        XCTAssertEqual(Categorizer.category(title: "Greek salad", ingredients: []), .salads)
        XCTAssertEqual(Categorizer.category(title: "Spicy hummus dip", ingredients: []), .snacks)
    }

    func testDutchTitles() {
        XCTAssertEqual(Categorizer.category(title: "Kip met rijst", ingredients: []), .mains)
        XCTAssertEqual(Categorizer.category(title: "Snelle tomatensoep", ingredients: []), .other)
        XCTAssertEqual(Categorizer.category(title: "Appeltaart", ingredients: []), .other)
        XCTAssertEqual(Categorizer.category(title: "Pannenkoeken", ingredients: []), .breakfast)
    }

    func testIngredientsNudgeWhenTitleIsVague() {
        XCTAssertEqual(Categorizer.category(title: "My favourite", ingredients: ingredients(["2 chicken breasts", "1 cup rice"])), .mains)
        XCTAssertEqual(Categorizer.category(title: "Nothing special", ingredients: []), .other)
    }

    /// A caption with a sub-heading but no "Ingredients" heading, and numbered lines that are amounts.
    func testAmountsListedAsStepsBecomeIngredients() {
        let caption = """
        Cheesy garlic flatbread with tomato curry

        For the flatbread dough:
        1. 3 cups flour
        2. 1/2 cup warm milk
        3. 1/2 cup warm water
        4. 2 tsp yeast
        5. 1 tsp salt

        For the curry:
        6. 500g chicken thighs
        7. 1 can tomatoes
        8. Mix the flour, milk, water, yeast and salt into a soft dough and rest it for an hour.
        9. Brown the chicken, add the tomatoes and simmer for 20 minutes.
        """
        let draft = CaptionParser.parse(caption)
        XCTAssertEqual(draft.ingredientCount, 7, "\(draft.sections.map { $0.items.map(\.name) })")
        XCTAssertEqual(draft.sections.first?.title, "For the flatbread dough")
        XCTAssertEqual(draft.steps.count, 2, "\(draft.steps)")
        XCTAssertTrue(draft.steps[0].hasPrefix("Mix the flour"))
    }

    func testStepsThatAreAllAmountsWithoutNumbers() {
        let steps = ["For the dough:", "3 cups flour", "1/2 cup warm milk", "1 tsp sugar", "Knead for 5 minutes."]
        let rescued = CaptionParser.rescueIngredients(from: steps)
        XCTAssertEqual(rescued.moved, 3)
        XCTAssertEqual(rescued.steps, ["Knead for 5 minutes."])
        XCTAssertEqual(rescued.sections.first?.title, "For the dough")
    }

    func testRealStepsStayStepsWhenNothingToRescue() {
        let steps = ["Preheat the oven to 200C.", "Bake 2 trays for 20 minutes."]
        XCTAssertEqual(CaptionParser.rescueIngredients(from: steps).moved, 0)
    }
}
