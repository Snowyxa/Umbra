import XCTest
@testable import RecipeKit

final class DutchNamesTests: XCTestCase {
    func testCommonNames() {
        XCTAssertEqual(DutchNames.translate("flour"), "bloem")
        XCTAssertEqual(DutchNames.translate("cilantro"), "koriander")
        XCTAssertEqual(DutchNames.translate("zucchini"), "courgette")
        XCTAssertEqual(DutchNames.translate("baking soda"), "zuiveringszout")
        XCTAssertEqual(DutchNames.translate("cornstarch"), "maïzena")
    }

    func testPluralFollowsEnglish() {
        XCTAssertEqual(DutchNames.translate("onion"), "ui")
        XCTAssertEqual(DutchNames.translate("onions"), "uien")
        XCTAssertEqual(DutchNames.translate("chicken breasts"), "kipfilets")
        XCTAssertEqual(DutchNames.translate("cherry tomatoes"), "kerstomaten")
    }

    func testDescriptionWordsAreIgnored() {
        XCTAssertEqual(DutchNames.translate("large red onion"), "rode ui")
        XCTAssertEqual(DutchNames.translate("finely chopped fresh parsley"), "peterselie")
        XCTAssertEqual(DutchNames.translate("Spring-onions (thinly sliced)"), "lente-uitjes")
    }

    func testNoGuessingFromPartOfAName() {
        XCTAssertNil(DutchNames.translate("garlic sauce"), "must not turn into plain garlic")
        XCTAssertNil(DutchNames.translate("chicken stock powder"))
    }

    func testCleaningAnAIAnswer() {
        XCTAssertEqual(DutchNames.clean(" \"Lente-uitjes.\" ", english: "spring onions"), "lente-uitjes")
        XCTAssertEqual(DutchNames.clean("2 el sojasaus", english: "soy sauce"), "sojasaus")
        XCTAssertEqual(DutchNames.clean("Parmezaanse kaas", english: "parmesan"), "Parmezaanse kaas")
        XCTAssertNil(DutchNames.clean("", english: "x"))
        XCTAssertNil(DutchNames.clean("200 g", english: "x"))
    }

    func testRecipeTakesDutchNamesByID() {
        let onion = Ingredient(quantity: 1, name: "onion")
        let rice = Ingredient(quantity: 200, unit: .gram, name: "rice")
        let recipe = Recipe(title: "x", sections: [IngredientSection(items: [onion, rice])])
        XCTAssertTrue(recipe.needsDutchNames)
        let named = recipe.withDutchNames([onion.id: "ui"])
        XCTAssertEqual(named.ingredients.map(\.dutchName), ["ui", nil])
        XCTAssertTrue(named.needsDutchNames)
        XCTAssertFalse(named.withDutchNames([rice.id: "rijst"]).needsDutchNames)
    }

    func testOldSavedRecipesStillLoad() throws {
        let json = #"{"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","name":"flour","original":"flour"}"#
        let item = try JSONDecoder().decode(Ingredient.self, from: Data(json.utf8))
        XCTAssertNil(item.dutchName)
    }

    func testLongestMatchWins() {
        XCTAssertEqual(DutchNames.translate("soy sauce"), "sojasaus")
        XCTAssertEqual(DutchNames.translate("red bell pepper"), "rode paprika")
        XCTAssertEqual(DutchNames.translate("ground beef"), "rundergehakt")
        XCTAssertEqual(DutchNames.translate("garlic powder"), "knoflookpoeder")
    }

    func testUnknownIsNil() {
        XCTAssertNil(DutchNames.translate("xanthan gum"))
        XCTAssertNil(DutchNames.translate(""))
    }
}

final class IngredientGrouperTests: XCTestCase {
    func items(_ lines: [String]) -> [Ingredient] { lines.compactMap(IngredientParser.parse) }

    func testKeepsTheRecipesOwnGroups() {
        let recipe = Recipe(title: "Bowl", sections: [
            IngredientSection(items: items(["2 chicken thighs"])),
            IngredientSection(title: "For the sauce", items: items(["2 tbsp soy sauce"]))
        ], steps: ["Make the sauce: mix it.", "Serve."])
        let result = IngredientGrouper.sections(for: recipe)
        XCTAssertFalse(result.guessed)
        XCTAssertEqual(result.sections, recipe.sections)
    }

    func testSplitsWhenStepsNameTheParts() {
        let recipe = Recipe(title: "Chicken with garlic sauce and flatbread", sections: [IngredientSection(items: items([
            "500 g chicken thighs", "1 tsp paprika", "250 g flour", "150 ml warm water", "1 tsp dry yeast",
            "150 g greek yogurt", "2 cloves garlic", "1 tbsp lemon juice", "salt"
        ]))], steps: [
            "For the flatbread, mix the flour, water and yeast and leave it to rise for an hour.",
            "To make the garlic sauce, stir the yogurt, garlic and lemon juice together.",
            "Rub the chicken with paprika and salt and grill it.",
            "Serve the chicken on the bread with the sauce and a pinch of salt."
        ])
        let result = IngredientGrouper.sections(for: recipe)
        XCTAssertTrue(result.guessed)
        let byTitle = Dictionary(uniqueKeysWithValues: result.sections.map { ($0.title ?? "", $0.items.map(\.name)) })
        XCTAssertEqual(byTitle["For the flatbread"], ["flour", "warm water", "dry yeast"])
        XCTAssertEqual(byTitle["For the garlic sauce"], ["greek yogurt", "garlic", "lemon juice"])
        XCTAssertEqual(byTitle[""], ["chicken thighs", "paprika", "salt"])
        XCTAssertNil(result.sections.first?.title, "The main list stays on top")
    }

    func testIngredientUsedInTwoPartsStaysOnTop() {
        let recipe = Recipe(title: "Pasta", sections: [IngredientSection(items: items([
            "200 g pasta", "2 cloves garlic", "100 ml cream", "50 g parmesan", "1 tbsp butter"
        ]))], steps: [
            "Make the sauce: melt the butter, add garlic, cream and parmesan.",
            "Cook the pasta and toss it with more garlic."
        ])
        let result = IngredientGrouper.sections(for: recipe)
        XCTAssertTrue(result.guessed)
        XCTAssertEqual(result.sections.last?.title, "For the sauce")
        XCTAssertEqual(result.sections.last?.items.map(\.name), ["cream", "parmesan", "butter"])
        XCTAssertEqual(result.sections.first?.items.map(\.name), ["pasta", "garlic"])
    }

    func testNoClearPartsLeavesListAlone() {
        let recipe = Recipe(title: "Eggs", sections: [IngredientSection(items: items([
            "3 eggs", "1 tbsp butter", "salt", "pepper"
        ]))], steps: ["Whisk the eggs.", "Cook them in butter with salt and pepper."])
        let result = IngredientGrouper.sections(for: recipe)
        XCTAssertFalse(result.guessed)
        XCTAssertEqual(result.sections.count, 1)
    }

    func testCookTheRiceIsNotAPartHeading() {
        XCTAssertNil(IngredientGrouper.part(of: "Cook rice: 20 minutes."))
        XCTAssertEqual(IngredientGrouper.part(of: "Meanwhile, make the peanut sauce by whisking"), "peanut sauce")
        XCTAssertEqual(IngredientGrouper.part(of: "Dough: knead for 10 minutes"), "dough")
    }

    func testHeadingStepCarriesOver() {
        let recipe = Recipe(title: "Pizza", sections: [IngredientSection(items: items([
            "300 g flour", "200 ml water", "1 tsp yeast", "200 g passata", "125 g mozzarella"
        ]))], steps: [
            "For the dough:", "Mix the flour, water and yeast.", "Knead and rest.",
            "For the topping:", "Spread passata on the base, add the mozzarella and bake."
        ])
        let result = IngredientGrouper.sections(for: recipe)
        let byTitle = Dictionary(uniqueKeysWithValues: result.sections.map { ($0.title ?? "", $0.items.map(\.name)) })
        XCTAssertEqual(byTitle["For the dough"], ["flour", "water", "yeast"])
        XCTAssertEqual(byTitle["For the topping"], ["passata", "mozzarella"])
    }

    func testStableIDs() {
        let id = UUID()
        XCTAssertEqual(IngredientGrouper.stableID(id, "sauce"), IngredientGrouper.stableID(id, "sauce"))
        XCTAssertNotEqual(IngredientGrouper.stableID(id, "sauce"), IngredientGrouper.stableID(id, "dough"))
    }
}

final class PartHeaderTests: XCTestCase {
    func testCapitalAndBareHeadings() {
        let draft = CaptionParser.parse("""
        Chicken shawarma bowls
        Ingredients:
        500g chicken thighs
        1 tsp cumin
        GARLIC SAUCE
        150g yogurt
        2 cloves garlic
        Quick pickles
        1 red onion
        100 ml vinegar
        Method:
        1. Grill the chicken.
        2. Stir the sauce.
        """)
        XCTAssertEqual(draft.sections.map(\.title), [nil, "Garlic sauce", "Quick pickles"])
        XCTAssertEqual(draft.sections[1].items.count, 2)
    }

    func testIngredientWithoutAmountIsNotAHeading() {
        let draft = CaptionParser.parse("""
        Noodles
        Ingredients:
        200g noodles
        Soy sauce
        1 tbsp honey
        Method:
        1. Cook the noodles.
        """)
        XCTAssertEqual(draft.sections.count, 1)
        XCTAssertTrue(draft.sections[0].items.map(\.name).contains("Soy sauce"))
    }
}
