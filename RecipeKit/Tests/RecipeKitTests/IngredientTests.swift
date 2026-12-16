import XCTest
@testable import RecipeKit

final class IngredientParserTests: XCTestCase {
    func parse(_ line: String) -> Ingredient {
        guard let item = IngredientParser.parse(line) else {
            XCTFail("Could not parse \(line)")
            return Ingredient(name: "")
        }
        return item
    }

    func testWholeNumberAndPluralName() {
        let item = parse("2 chicken breasts")
        XCTAssertEqual(item.quantity, 2)
        XCTAssertNil(item.unit)
        XCTAssertEqual(item.name, "chicken breasts")
    }

    func testMixedFractionWithCups() {
        let item = parse("1 1/2 cups flour")
        XCTAssertEqual(item.quantity, 1.5)
        XCTAssertEqual(item.unit, .cup)
        XCTAssertEqual(item.name, "flour")
    }

    func testUnicodeFraction() {
        let item = parse("½ tsp salt")
        XCTAssertEqual(item.quantity, 0.5)
        XCTAssertEqual(item.unit, .teaspoon)
        XCTAssertEqual(item.name, "salt")
    }

    func testUnicodeFractionAfterNumber() {
        let item = parse("1½ tbsp soy sauce")
        XCTAssertEqual(item.quantity, 1.5)
        XCTAssertEqual(item.unit, .tablespoon)
        XCTAssertEqual(item.name, "soy sauce")
    }

    func testGluedGramsAndNote() {
        let item = parse("200g butter, softened")
        XCTAssertEqual(item.quantity, 200)
        XCTAssertEqual(item.unit, .gram)
        XCTAssertEqual(item.name, "butter")
        XCTAssertEqual(item.note, "softened")
    }

    func testRangeWithCloves() {
        let item = parse("2-3 cloves garlic")
        XCTAssertEqual(item.quantity, 2)
        XCTAssertEqual(item.quantityHigh, 3)
        XCTAssertEqual(item.unit, .clove)
        XCTAssertEqual(item.name, "garlic")
    }

    func testRangeWithWordTo() {
        let item = parse("3 to 4 tbsp honey")
        XCTAssertEqual(item.quantity, 3)
        XCTAssertEqual(item.quantityHigh, 4)
        XCTAssertEqual(item.unit, .tablespoon)
    }

    func testBracketSizeBeforeUnit() {
        let item = parse("1 (400g) can tomatoes")
        XCTAssertEqual(item.quantity, 1)
        XCTAssertEqual(item.unit, .can)
        XCTAssertEqual(item.name, "tomatoes")
        XCTAssertEqual(item.note, "400g")
    }

    func testToTasteHasNoAmount() {
        let item = parse("salt to taste")
        XCTAssertNil(item.quantity)
        XCTAssertEqual(item.name, "salt")
        XCTAssertEqual(item.note, "to taste")
    }

    func testBulletsAndEmojiAreStripped() {
        XCTAssertEqual(parse("- 100g sugar").name, "sugar")
        XCTAssertEqual(parse("• 2 eggs").name, "eggs")
        XCTAssertEqual(parse("🧄 3 cloves garlic").unit, .clove)
        XCTAssertEqual(parse("✔️ 1 cup milk").unit, .cup)
    }

    func testDutchUnits() {
        let oil = parse("2 el olijfolie")
        XCTAssertEqual(oil.unit, .tablespoon)
        XCTAssertEqual(oil.name, "olijfolie")
        let cumin = parse("1 tl komijn")
        XCTAssertEqual(cumin.unit, .teaspoon)
        let flour = parse("250 gram bloem")
        XCTAssertEqual(flour.unit, .gram)
        XCTAssertEqual(flour.name, "bloem")
        XCTAssertEqual(parse("3 eetlepels yoghurt").unit, .tablespoon)
    }

    func testDecimalWithComma() {
        let item = parse("1,5 l bouillon")
        XCTAssertEqual(item.quantity, 1.5)
        XCTAssertEqual(item.unit, .liter)
    }

    func testOfIsDropped() {
        let item = parse("2 cups of rice")
        XCTAssertEqual(item.name, "rice")
        let pinch = parse("a pinch of chili flakes")
        XCTAssertEqual(pinch.quantity, 1)
        XCTAssertEqual(pinch.unit, .pinch)
        XCTAssertEqual(pinch.name, "chili flakes")
    }

    func testUnitWordInsideNameIsNotAUnit() {
        let item = parse("2 green onions")
        XCTAssertNil(item.unit)
        XCTAssertEqual(item.name, "green onions")
        let lemons = parse("2 large lemons")
        XCTAssertNil(lemons.unit)
    }

    func testArticleAWithoutUnitKeepsWords() {
        let item = parse("A little butter")
        XCTAssertNil(item.quantity)
        XCTAssertEqual(item.name, "A little butter")
    }

    func testFluidOunces() {
        let item = parse("4 fl oz cream")
        XCTAssertEqual(item.unit, .fluidOunce)
        XCTAssertEqual(item.name, "cream")
    }

    func testTrailingBracketIsANote() {
        let item = parse("100g feta (crumbled)")
        XCTAssertEqual(item.name, "feta")
        XCTAssertEqual(item.note, "crumbled")
    }

    func testEmptyAndSymbolLinesAreNil() {
        XCTAssertNil(IngredientParser.parse(""))
        XCTAssertNil(IngredientParser.parse("   "))
        XCTAssertNil(IngredientParser.parse("— • —"))
    }

    func testLooksLikeIngredient() {
        XCTAssertTrue(IngredientParser.looksLikeIngredient("2 eggs"))
        XCTAssertTrue(IngredientParser.looksLikeIngredient("Salt and pepper"))
        XCTAssertFalse(IngredientParser.looksLikeIngredient("1 hour in the fridge", requireAmount: true))
        XCTAssertFalse(IngredientParser.looksLikeIngredient("Mix everything together until smooth and shiny."))
        XCTAssertFalse(IngredientParser.looksLikeIngredient("Fresh basil", requireAmount: true))
    }

    func testOriginalLineIsKept() {
        XCTAssertEqual(parse("• 2 eggs").original, "2 eggs")
    }
}

final class AmountAndUnitTests: XCTestCase {
    func testFractionsFormatNicely() {
        XCTAssertEqual(AmountFormatter.string(0.5), "½")
        XCTAssertEqual(AmountFormatter.string(1.5), "1½")
        XCTAssertEqual(AmountFormatter.string(0.25), "¼")
        XCTAssertEqual(AmountFormatter.string(0.333), "⅓")
        XCTAssertEqual(AmountFormatter.string(2.0 / 3.0), "⅔")
        XCTAssertEqual(AmountFormatter.string(0.75), "¾")
        XCTAssertEqual(AmountFormatter.string(0.125), "⅛")
        XCTAssertEqual(AmountFormatter.string(3), "3")
        XCTAssertEqual(AmountFormatter.string(250), "250")
        XCTAssertEqual(AmountFormatter.string(12.4), "12")
        XCTAssertEqual(AmountFormatter.string(1.4), "1.4")
    }

    func testDisplaySplitsAmountAndName() {
        let item = IngredientParser.parse("1 1/2 cups flour, sifted")!
        let shown = item.display()
        XCTAssertEqual(shown.amount, "1½ cups")
        XCTAssertEqual(shown.name, "flour, sifted")
        XCTAssertEqual(item.line(), "1½ cups flour, sifted")
    }

    func testDisplayWithoutAmount() {
        let item = IngredientParser.parse("pepper to taste")!
        XCTAssertEqual(item.display().amount, "")
        XCTAssertEqual(item.display().name, "pepper, to taste")
    }

    func testSingularUnitLabel() {
        let item = IngredientParser.parse("1 cup milk")!
        XCTAssertEqual(item.display().amount, "1 cup")
        XCTAssertEqual(item.display(multiplier: 2).amount, "2 cups")
    }

    func testCompactUnitsAreGlued() {
        XCTAssertEqual(IngredientParser.parse("200 g pasta")!.display().amount, "200g")
    }

    func testRangeDisplay() {
        XCTAssertEqual(IngredientParser.parse("2-3 cloves garlic")!.display().amount, "2–3 cloves")
    }

    func testMultiplierScalesAmount() {
        let item = IngredientParser.parse("2 eggs")!
        XCTAssertEqual(item.display(multiplier: 1.5).amount, "3")
        XCTAssertEqual(item.display(multiplier: 0.25).amount, "½")
    }

    func testCupsToMetric() {
        let (value, unit) = UnitConverter.convert(1, .cup, to: .metric)
        XCTAssertEqual(unit, .milliliter)
        XCTAssertEqual(value, 240)
    }

    func testOuncesAndPoundsToMetric() {
        XCTAssertEqual(UnitConverter.convert(4, .ounce, to: .metric).1, .gram)
        XCTAssertEqual(UnitConverter.convert(4, .ounce, to: .metric).0, 115)
        let pounds = UnitConverter.convert(3, .pound, to: .metric)
        XCTAssertEqual(pounds.1, .kilogram)
        XCTAssertEqual(pounds.0, 1.35, accuracy: 0.001)
    }

    func testGramsToUS() {
        let small = UnitConverter.convert(100, .gram, to: .us)
        XCTAssertEqual(small.1, .ounce)
        XCTAssertEqual(small.0, 3.5)
        let big = UnitConverter.convert(1, .kilogram, to: .us)
        XCTAssertEqual(big.1, .pound)
        XCTAssertEqual(big.0, 2.25)
    }

    func testMillilitersToUS() {
        XCTAssertEqual(UnitConverter.convert(240, .milliliter, to: .us).1, .cup)
        XCTAssertEqual(UnitConverter.convert(240, .milliliter, to: .us).0, 1)
        XCTAssertEqual(UnitConverter.convert(30, .milliliter, to: .us).1, .tablespoon)
        XCTAssertEqual(UnitConverter.convert(5, .milliliter, to: .us).1, .teaspoon)
    }

    func testCountUnitsNeverChange() {
        XCTAssertEqual(UnitConverter.convert(2, .clove, to: .metric).1, .clove)
        XCTAssertEqual(UnitConverter.convert(2, .can, to: .us).0, 2)
    }

    func testSpoonsStayInMetric() {
        XCTAssertEqual(UnitConverter.convert(2, .tablespoon, to: .metric).1, .tablespoon)
    }

    func testDisplayConvertsSystems() {
        let butter = IngredientParser.parse("1 cup butter")!
        XCTAssertEqual(butter.display(system: .metric).amount, "240ml")
        let flour = IngredientParser.parse("500g flour")!
        XCTAssertEqual(flour.display(system: .us).amount, "1 lb")
    }

    func testTemperatureConversion() {
        XCTAssertEqual(UnitConverter.convertTemperatures(in: "Bake at 180°C for 20 minutes", to: .us), "Bake at 355°F for 20 minutes")
        XCTAssertEqual(UnitConverter.convertTemperatures(in: "Preheat to 400 °F.", to: .metric), "Preheat to 205°C.")
        XCTAssertEqual(UnitConverter.convertTemperatures(in: "Bake at 180°C", to: .original), "Bake at 180°C")
    }
}

final class ScalingTests: XCTestCase {
    func sample() -> Recipe {
        Recipe(title: "Test", servings: 4, sections: [
            IngredientSection(items: [IngredientParser.parse("2 eggs")!, IngredientParser.parse("2-3 cloves garlic")!,
                                      IngredientParser.parse("salt to taste")!])
        ])
    }

    func testScalingDoublesAmounts() {
        let scaled = sample().scaled(to: 8)
        XCTAssertEqual(scaled.servings, 8)
        XCTAssertEqual(scaled.ingredients[0].quantity, 4)
        XCTAssertEqual(scaled.ingredients[1].quantityHigh, 6)
        XCTAssertNil(scaled.ingredients[2].quantity)
    }

    func testScalingDown() {
        let scaled = sample().scaled(to: 1)
        XCTAssertEqual(scaled.ingredients[0].quantity, 0.5)
        XCTAssertEqual(scaled.ingredients[0].display().amount, "½")
    }

    func testServingsNeverBelowOne() {
        XCTAssertEqual(sample().scaled(to: 0).servings, 1)
        XCTAssertEqual(Recipe(title: "x", servings: 0).servings, 1)
    }

    func testAllIngredientsAcrossSections() {
        var recipe = sample()
        recipe.sections.append(IngredientSection(title: "Sauce", items: [IngredientParser.parse("1 tbsp mayo")!]))
        XCTAssertEqual(recipe.allIngredients.count, 4)
    }

    func testTotalMinutesAndCreatorLabel() {
        var recipe = Recipe(title: "x", creatorName: "Sam", creatorHandle: "sam.cooks", prepMinutes: 10, cookMinutes: 25)
        XCTAssertEqual(recipe.totalMinutes, 35)
        XCTAssertEqual(recipe.creatorLabel, "@sam.cooks")
        recipe.creatorHandle = ""
        XCTAssertEqual(recipe.creatorLabel, "Sam")
        XCTAssertNil(Recipe(title: "y").totalMinutes)
    }

    func testRecipeRoundTripsThroughJSON() throws {
        var recipe = sample()
        recipe.savedAt = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let data = try JSONEncoder().encode(recipe)
        let back = try JSONDecoder().decode(Recipe.self, from: data)
        XCTAssertEqual(back, recipe)
    }
}
