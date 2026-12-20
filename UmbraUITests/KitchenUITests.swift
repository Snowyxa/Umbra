import XCTest

/// Kitchen: recipe box, recipe page, own folders, add page, switched off.
final class KitchenUITests: UmbraUITestCase {
    func testKitchenRecipeBoxAndRecipePage() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 20))
        element("tab-kitchen").tap()
        let bowl = element("recipe-Crispy Chicken Rice Bowl")
        XCTAssertTrue(bowl.waitForExistence(timeout: 15), "Sample recipes show in the grid")
        XCTAssertTrue(element("recipeSearch").exists)
        sleep(1)
        screenshot("12-kitchen")

        // Folders filter the grid.
        element("folder-Breakfast").tap()
        XCTAssertTrue(element("recipe-Overnight Oats").waitForExistence(timeout: 15))
        XCTAssertTrue(waitForGone(bowl), "Breakfast hides the rice bowl")
        element("folder-All").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 15))

        // Search.
        let search = element("recipeSearch")
        search.tap()
        sleep(1)
        search.typeText("banana")
        XCTAssertEqual(search.value as? String, "banana", "Typed into the search field")
        XCTAssertTrue(element("recipe-Banana Bread").waitForExistence(timeout: 15))
        XCTAssertTrue(waitForGone(bowl, timeout: 20), "Search hides the rice bowl")
        app.buttons["Clear search"].firstMatch.tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 20))

        // Recipe page: servings stepper rescales.
        bowl.tap()
        XCTAssertTrue(element("recipeTitle").waitForExistence(timeout: 15))
        XCTAssertEqual(element("servingsCount").label, "2")
        element("servingsUp").tap()
        element("servingsUp").tap()
        XCTAssertEqual(element("servingsCount").label, "4")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '300g rice'")).firstMatch.waitForExistence(timeout: 15),
                      "150 g rice doubles to 300 g")
        screenshot("12b-recipe-ingredients")

        // EN | NL: Dutch shop names, then back to English.
        element("ingredientLanguage").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '300g rijst'")).firstMatch.waitForExistence(timeout: 15),
                      "rice shows as rijst in Dutch")
        screenshot("12b2-recipe-ingredients-dutch")
        element("ingredientLanguage").tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '300g rice'")).firstMatch.waitForExistence(timeout: 15))

        element("tab-directions").tap()
        XCTAssertTrue(element("step-1").waitForExistence(timeout: 15))
        screenshot("12c-recipe-directions")

        // I ate this → shows in Health.
        element("ateThis").tap()
        XCTAssertTrue(app.staticTexts["ADDED TO TODAY"].waitForExistence(timeout: 15))
        element("closeRecipe").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 15))
        element("tab-health").tap()
        XCTAssertTrue(element("mealsCard").waitForExistence(timeout: 15))
        let meal = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Crispy Chicken Rice Bowl'")).firstMatch
        XCTAssertTrue(meal.waitForExistence(timeout: 15), "The meal shows in Health")
        sleep(1)
        screenshot("12d-health-meals")
    }

    func testKitchenOwnFoldersAndDragging() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 20))
        element("tab-kitchen").tap()
        let bowl = element("recipe-Crispy Chicken Rice Bowl")
        XCTAssertTrue(bowl.waitForExistence(timeout: 15))

        // + next to the folders makes a new one.
        element("addFolder").tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 15))
        name.tap()
        name.typeText("Weeknight")
        app.alerts.buttons["Create"].firstMatch.tap()
        let weeknight = element("folder-Weeknight")
        XCTAssertTrue(weeknight.waitForExistence(timeout: 15), "The new folder shows next to the others")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH 'Nothing here yet'")).firstMatch.waitForExistence(timeout: 15),
                      "A new folder starts empty")

        // Holding a recipe lifts it for dragging. This used to close the app (the drag preview read the
        // app's environment, which previews don't get).
        bowl.press(forDuration: 1.5)
        sleep(1)
        XCTAssertEqual(app.state, .runningForeground, "Holding a recipe must not crash the app")
        XCTAssertTrue(bowl.waitForExistence(timeout: 15))

        // Put a recipe in the folder from its menu. (Dragging works on a real iPhone, but the
        // simulator can't drive SwiftUI drag and drop from a test.)
        element("folder-All").tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 15))
        bowl.tap()
        XCTAssertTrue(element("recipeMore").waitForExistence(timeout: 15))
        element("recipeMore").tap()
        app.buttons["Move to folder"].firstMatch.tap()
        app.buttons["Weeknight"].firstMatch.tap()
        element("closeRecipe").tap()
        XCTAssertTrue(weeknight.waitForExistence(timeout: 15))
        weeknight.tap()
        XCTAssertTrue(bowl.waitForExistence(timeout: 15), "The rice bowl is in Weeknight now")
        XCTAssertTrue(waitForGone(element("recipe-Overnight Oats")), "Other recipes stay out")
        sleep(1)
        screenshot("12e-kitchen-folders")
    }

    func testKitchenAddPage() {
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 20))
        element("tab-kitchen").tap()
        element("addRecipe").tap()
        XCTAssertTrue(element("recipeLink").waitForExistence(timeout: 15))
        XCTAssertTrue(element("saveRecipe").exists)
        screenshot("12e-add-recipe")
        element("closeAddRecipe").tap()
        XCTAssertTrue(waitForGone(element("recipeLink"), timeout: 20))
    }

    func testKitchenSwitchedOffHidesEverything() {
        XCTAssertTrue(element("tab-health").waitForExistence(timeout: 30))
        XCTAssertFalse(element("tab-kitchen").exists, "No Kitchen tab when it's off")
        element("tab-health").tap()
        XCTAssertTrue(element("heartRateCard").waitForExistence(timeout: 15))
        XCTAssertFalse(element("mealsCard").exists, "No meals in Health when it's off")

        // Switching it back on in Profile brings the tab back.
        element("tab-home").tap()
        element("profileButton").tap()
        let kitchenPage = element("settingsKitchen")
        XCTAssertTrue(kitchenPage.waitForExistence(timeout: 15))
        for _ in 0..<6 where !kitchenPage.isHittable { app.swipeUp() }
        kitchenPage.tap()
        let toggle = element("kitchenToggle")
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        for _ in 0..<6 where !toggle.isHittable { app.swipeUp() }
        screenshot("12f-profile-kitchen-switch")
        // Tap the switch knob itself (a plain tap on the row's middle can miss it).
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1", "Kitchen is on")
        element("closeSettingsPage").tap()
        element("closeProfile").tap()
        XCTAssertTrue(element("tab-kitchen").waitForExistence(timeout: 15))
    }
}
