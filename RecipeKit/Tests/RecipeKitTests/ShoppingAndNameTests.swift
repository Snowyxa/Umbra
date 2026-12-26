import XCTest
@testable import RecipeKit

final class ShoppingListTests: XCTestCase {
    private func items(_ lines: String...) -> [Ingredient] { lines.compactMap { IngredientParser.parse($0) } }

    func testSameProductIsAddedUp() {
        var list = ShoppingList.adding(items("200 g rice", "2 onions"), from: "Bowl", to: []) { $0.name == "rice" ? "rijst" : nil }
        list = ShoppingList.adding(items("150 g rice", "water"), from: "Curry", to: list) { $0.name == "rice" ? "rijst" : nil }
        XCTAssertEqual(list.map(\.name), ["rijst", "onions"], "One line for rice, and nobody buys water")
        XCTAssertEqual(list[0].amountText, "350g")
        XCTAssertEqual(list[0].original, "rice")
        XCTAssertEqual(list[0].recipes, ["Bowl", "Curry"])
    }

    func testDifferentUnitsStayApartAndTickedLinesAreLeftAlone() {
        var list = ShoppingList.adding(items("200 g tomatoes"), from: nil, to: []) { _ in "tomaten" }
        list = ShoppingList.adding(items("2 tomatoes"), from: nil, to: list) { _ in "tomaten" }
        XCTAssertEqual(list.map(\.amountText), ["200g + 2"])
        list[0].done = true
        XCTAssertEqual(ShoppingList.adding(typed: "tomaten", to: list).count, 2)
        XCTAssertEqual(ShoppingList.adding(typed: "  ", to: list).count, 1)
    }

    func testWhereToFindIt() {
        XCTAssertEqual(Shop.usuallySelling("rijst"), Shop.allCases)
        XCTAssertEqual(Shop.usuallySelling("Uien"), Shop.allCases, "One or more, capital or not")
        XCTAssertEqual(Shop.usuallySelling("slagroom (room 35%)"), Shop.allCases)
        XCTAssertEqual(Shop.usuallySelling("tahin"), [.colruyt, .albertHeijn], "A small shop rarely has it")
        XCTAssertEqual(Shop.usuallySelling("unicorn dust"), [], "It says it doesn't know instead of guessing")
    }

    /// A typing mistake in the list of special things would quietly say "everywhere".
    func testSpecialThingsAreRealShopNames() {
        for word in Shop.special {
            XCTAssertEqual(Shop.usuallySelling(word).count, 2, word)
            XCTAssertTrue(DutchNames.table.values.contains { $0.split(separator: "|").contains { RecipeBox.fold(String($0)).hasPrefix(word) } }, word)
        }
    }
}

final class RecipeNamerTests: XCTestCase {
    private let chicken = ["2 chicken breasts", "250 g pasta", "3 cloves garlic", "1 tsp salt"].compactMap { IngredientParser.parse($0) }

    func testHypeBecomesTheDish() {
        XCTAssertEqual(RecipeNamer.best(title: "You need to try this", caption: "Save this for later! Creamy garlic chicken pasta, ready in 20 min.", ingredients: chicken),
                       "Creamy garlic chicken pasta")
        XCTAssertEqual(RecipeNamer.best(title: "Untitled recipe", caption: "", ingredients: chicken), "Chicken breasts with pasta")
    }

    func testGoodNamesStay() {
        for title in ["Marry me chicken", "Crème brûlée", "Pasta met spinazie"] {
            XCTAssertEqual(RecipeNamer.best(title: title, caption: "The best tomato soup", ingredients: chicken), title)
        }
    }

    func testSearchFindsDutchNamesAndTheCaption() {
        let rice = Ingredient(name: "rice", dutchName: "rijst")
        let recipe = Recipe(title: "Bowl", caption: "high protein lunch", sections: [IngredientSection(items: [rice])])
        XCTAssertEqual(RecipeBox.search([recipe], query: "rijst protein").count, 1)
    }
}
