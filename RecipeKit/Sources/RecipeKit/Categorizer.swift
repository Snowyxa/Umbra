import Foundation

/// Picks an auto-folder from the title and ingredients, by keywords in English and Dutch.
public enum Categorizer {
    /// Checked in this order; the title counts three times as much as an ingredient.
    static let keywords: [(RecipeCategory, [String])] = [
        (.drinks, ["smoothie", "shake", "latte", "coffee", "cocktail", "mocktail", "lemonade", "juice", "tea", "matcha",
                   "milkshake", "drink", "spritz", "koffie", "thee", "sap", "limonade", "frappe", "chai"]),
        (.breakfast, ["breakfast", "pancake", "pancakes", "waffle", "waffles", "oats", "oatmeal", "porridge", "granola",
                      "overnight oats", "omelette", "omelet", "french toast", "scrambled", "eggs benedict", "yogurt bowl",
                      "ontbijt", "pannenkoek", "pannenkoeken", "havermout", "wentelteefjes", "brunch"]),
        (.desserts, ["dessert", "cake", "cheesecake", "brownie", "brownies", "cookie", "cookies", "ice cream", "tiramisu",
                     "pudding", "mousse", "tart", "pie", "chocolate", "custard", "crumble", "fudge", "sorbet", "toetje",
                     "taart", "ijs", "koekjes", "nagerecht", "panna cotta", "churros"]),
        (.baking, ["bread", "banana bread", "focaccia", "loaf", "muffin", "muffins", "scones", "croissant", "bagel", "buns",
                   "sourdough", "brood", "bakken", "cinnamon rolls", "rolls", "dough"]),
        (.soups, ["soup", "broth", "ramen", "pho", "chowder", "bisque", "stew", "soep", "bouillon", "gazpacho", "minestrone"]),
        (.salads, ["salad", "slaw", "coleslaw", "salade", "caesar", "poke bowl", "tabbouleh"]),
        (.snacks, ["snack", "snacks", "dip", "hummus", "bites", "energy balls", "protein balls", "chips", "nachos", "popcorn",
                   "guacamole", "bars", "crackers", "toast", "wrap", "tapas", "borrel", "hapjes", "spring rolls"]),
        (.sides, ["side", "fries", "mash", "mashed potatoes", "roasted vegetables", "rice", "garlic bread", "naan",
                  "bijgerecht", "puree", "potato wedges", "wedges", "slaw"]),
        (.mains, ["chicken", "beef", "steak", "pork", "lamb", "salmon", "fish", "shrimp", "prawn", "tofu", "pasta", "spaghetti",
                  "lasagna", "lasagne", "curry", "burger", "tacos", "burrito", "pizza", "risotto", "stir fry", "noodles",
                  "dinner", "lunch", "katsu", "kip", "rundvlees", "varkensvlees", "zalm", "vis", "gehakt", "ovenschotel",
                  "stamppot", "biryani", "bowl", "meatballs", "gnocchi", "paella", "chili"])
    ]

    public static func category(title: String, ingredients: [Ingredient]) -> RecipeCategory {
        let titleText = " " + normalize(title) + " "
        let ingredientText = " " + ingredients.map { normalize($0.name) }.joined(separator: " | ") + " "
        var best: (RecipeCategory, Int)?
        for (category, words) in keywords {
            var score = 0
            for word in words {
                let needle = " " + word + " "
                if titleText.contains(needle) { score += 3 + word.count / 6 }
                // Ingredients only nudge sweet things ("chocolate") and mains ("chicken").
                if ([.mains, .desserts, .drinks] as [RecipeCategory]).contains(category), ingredientText.contains(needle) { score += 1 }
            }
            if score > 0, score > (best?.1 ?? 0) { best = (category, score) }
        }
        return best?.0 ?? .other
    }

    /// Lowercase, no accents, punctuation as spaces, simple plurals kept as written.
    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        let mapped = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }
}
