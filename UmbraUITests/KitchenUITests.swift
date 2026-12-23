import XCTest

/// Kitchen: the recipe box, a recipe, "I ate this", own folders and adding a link.
final class KitchenUITests: UmbraUITestCase {
    func testRecipeFromBoxToHealth() {
        open("tab-kitchen", expect: "recipe-Crispy Chicken Rice Bowl")
        let bowl = element("recipe-Crispy Chicken Rice Bowl")
        screenshot("12-kitchen")

        // Holding a recipe lifts it for dragging. This once closed the app, so it stays tested.
        bowl.press(forDuration: 0.9)
        XCTAssertEqual(app.state, .runningForeground, "Holding a recipe must not crash the app")

        let search = element("recipeSearch")
        search.tap()
        search.typeText("banana")
        XCTAssertTrue(waitForGone(bowl), "Search hides the rice bowl")
        XCTAssertTrue(element("recipe-Banana Bread").exists)
        app.buttons["Clear search"].firstMatch.tap()

        // The page scales amounts with the servings, and shows Dutch shop names.
        open("recipe-Crispy Chicken Rice Bowl", expect: "recipeTitle")
        XCTAssertEqual(element("servingsCount").label, "2")
        element("servingsUp").tap()
        element("servingsUp").tap()
        XCTAssertTrue(text(containing: "300g rice").waitForExistence(timeout: 15), "150 g rice doubles to 300 g")
        element("ingredientLanguage").tap()
        XCTAssertTrue(text(containing: "300g rijst").waitForExistence(timeout: 15), "rice shows as rijst in Dutch")
        screenshot("12b-recipe-dutch")
        open("tab-directions", expect: "step-1")

        // The third tab puts it on the shopping list, with Dutch shop names.
        open("tab-shopping", expect: "addToShopping")
        for _ in 0..<4 where !element("addToShopping").isHittable { app.swipeUp() }
        element("addToShopping").tap()
        open("addToShopping", expect: "tick-rijst")
        element("tick-rijst").tap()
        XCTAssertTrue(element("clearBought").waitForExistence(timeout: 15), "Ticked things move to the basket")
        screenshot("12c-shopping")
        close("closeShopping")

        // I ate this → shows in Health.
        element("ateThis").tap()
        XCTAssertTrue(text(containing: "ADDED TO TODAY").waitForExistence(timeout: 15))
        element("closeRecipe").tap()
        open("tab-health", expect: "mealsCard")
        XCTAssertTrue(text(containing: "Crispy Chicken Rice Bowl").waitForExistence(timeout: 15), "The meal shows in Health")
    }

    func testOwnFoldersAndAddPage() {
        open("tab-kitchen", expect: "recipe-Crispy Chicken Rice Bowl")
        let bowl = element("recipe-Crispy Chicken Rice Bowl")

        open("addRecipe", expect: "recipeLink")
        XCTAssertTrue(element("saveRecipe").exists)
        close("closeAddRecipe")

        // + next to the folders makes a new one, which starts empty.
        element("addFolder").tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        name.tap()
        name.typeText("Weeknight")
        app.alerts.buttons["Create"].firstMatch.tap()
        XCTAssertTrue(element("folder-Weeknight").waitForExistence(timeout: 15))
        XCTAssertTrue(waitForGone(bowl), "A new folder starts empty")

        // Put a recipe in it from the recipe's menu. (Dragging works on an iPhone, but a test can't drive it.)
        open("folder-All", expect: "recipe-Crispy Chicken Rice Bowl")
        open("recipe-Crispy Chicken Rice Bowl", expect: "recipeMore")
        element("recipeMore").tap()
        app.buttons["Move to folder"].firstMatch.tap()
        app.buttons["Weeknight"].firstMatch.tap()
        element("closeRecipe").tap()
        open("folder-Weeknight", expect: "recipe-Crispy Chicken Rice Bowl")
        XCTAssertTrue(waitForGone(element("recipe-Overnight Oats")), "Other recipes stay out")
        screenshot("12e-kitchen-folders")
    }
}
