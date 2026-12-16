import Foundation
import RecipeKit

/// A few made-up recipes so UI tests and screenshots have something to show.
enum SampleRecipes {
    static var all: [Recipe] {
        [
            make(
                title: "Crispy Chicken Rice Bowl",
                handle: "umbra.kitchen",
                category: .mains,
                servings: 2, prep: 10, cook: 20,
                ingredients: ["2 chicken thighs", "150 g rice", "1 tbsp soy sauce", "1 tsp honey", "2 spring onions", "1 tbsp sesame oil"],
                steps: [
                    "Rinse the rice and cook it with 300 ml water for 12 minutes.",
                    "Fry the chicken thighs skin side down in the sesame oil until crisp, about 8 minutes per side.",
                    "Mix the soy sauce and honey, then brush it over the chicken.",
                    "Slice the chicken, serve on the rice and top with the spring onions."
                ],
                daysAgo: 0
            ),
            make(
                title: "Overnight Oats",
                handle: "morning.fuel",
                category: .breakfast,
                servings: 1, prep: 5, cook: nil,
                ingredients: ["50 g oats", "150 ml milk", "100 g greek yogurt", "1 tbsp chia seeds", "1 banana"],
                steps: [
                    "Stir the oats, milk, greek yogurt and chia seeds together in a jar.",
                    "Leave in the fridge overnight.",
                    "Top with the sliced banana in the morning."
                ],
                daysAgo: 1
            ),
            make(
                title: "Banana Bread",
                handle: "slowbakes",
                category: .baking,
                servings: 8, prep: 15, cook: 55,
                ingredients: ["3 ripe bananas", "80 g butter, melted", "150 g sugar", "1 egg", "200 g flour", "1 tsp baking soda", "1 pinch salt"],
                steps: [
                    "Heat the oven to 175 °C.",
                    "Mash the bananas and mix in the butter, sugar and egg.",
                    "Fold in the flour, baking soda and salt.",
                    "Bake in a lined tin for 55 minutes."
                ],
                daysAgo: 2
            ),
            make(
                title: "Protein Iced Coffee",
                handle: "liftandsip",
                category: .drinks,
                servings: 1, prep: 3, cook: nil,
                ingredients: ["1 shot espresso", "250 ml milk", "1 scoop protein powder", "1 handful ice"],
                steps: [
                    "Shake the milk and protein powder until smooth.",
                    "Pour over the ice and add the espresso."
                ],
                daysAgo: 3
            )
        ]
    }

    private static func make(
        title: String, handle: String, category: RecipeCategory,
        servings: Int, prep: Int?, cook: Int?,
        ingredients: [String], steps: [String], daysAgo: Int
    ) -> Recipe {
        let draft = RecipeDraft(
            title: title,
            servings: servings,
            prepMinutes: prep,
            cookMinutes: cook,
            sections: [IngredientSection(title: nil, items: ingredients.compactMap(IngredientParser.parse))],
            steps: steps
        )
        var recipe = RecipeBuilder.make(
            from: draft, caption: "", sourceURL: "https://example.com/\(handle)",
            platform: .web, creatorName: handle, creatorHandle: handle,
            imageFile: nil, creatorAvatarFile: nil
        )
        recipe.category = category
        recipe.savedAt = Date().addingTimeInterval(-Double(daysAgo) * 86_400)
        return recipe
    }
}
