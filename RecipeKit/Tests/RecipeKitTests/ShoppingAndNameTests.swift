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

    func testShopLinks() {
        for shop in Shop.allCases {
            let url = shop.searchURL(for: "crème & fraîche")
            XCTAssertEqual(url?.scheme, "https", shop.title)
            XCTAssertNotNil(url.flatMap(LinkPolicy.safe), shop.title)
            XCTAssertEqual(url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems?.first?.value }, "crème & fraîche")
        }
        XCTAssertEqual(Shop.albertHeijn.searchURL(for: "melk")?.absoluteString, "https://www.ah.be/zoeken?query=melk")
        XCTAssertEqual(ShoppingItem(name: "selder (selderij), fijn").searchTerm, "selder")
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
