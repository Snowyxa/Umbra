import Foundation

/// Gives a recipe a name you can find back. Captions often start with "You NEED to try this!!", which says nothing.
/// So a title that names no food is replaced by the dish the caption talks about, or by its main ingredients.
public enum RecipeNamer {
    static let dishes: Set<String> = [
        "pasta", "spaghetti", "lasagna", "lasagne", "gnocchi", "noodles", "ramen", "risotto", "curry", "bowl", "bowls", "soup", "stew", "chili",
        "salad", "burger", "burgers", "sandwich", "wrap", "wraps", "tacos", "taco", "burrito", "burritos", "quesadilla", "quesadillas", "pizza", "flatbread",
        "bread", "focaccia", "toast", "pancakes", "waffles", "oats", "oatmeal", "omelette", "omelet", "frittata", "shakshuka", "cake", "cheesecake", "brownies",
        "cookies", "muffins", "pie", "tart", "pudding", "mousse", "tiramisu", "smoothie", "shake", "latte", "dip", "hummus", "guacamole", "fries", "wedges",
        "casserole", "meatballs", "skewers", "nuggets", "wings", "steak", "roast", "paella", "biryani", "katsu", "teriyaki", "stirfry", "traybake", "sushi",
        "dumplings", "enchiladas", "fajitas", "nachos", "crumble", "granola", "bites", "bars",
        "soep", "stoofpot", "salade", "ovenschotel", "pannenkoeken", "wafels", "taart", "koekjes", "brood", "stamppot", "havermout", "frietjes", "balletjes", "broodje"
    ]
    static let stops: Set<String> = [
        "the", "a", "an", "this", "that", "these", "those", "my", "your", "our", "his", "her", "best", "ever", "easiest", "easy", "quick", "perfect", "favourite",
        "favorite", "amazing", "delicious", "ultimate", "viral", "famous", "insane", "literally", "try", "make", "making", "made", "need", "love", "eat", "eating",
        "is", "are", "was", "and", "or", "of", "for", "with", "to", "in", "on", "into", "over", "you", "i", "we", "it", "so", "if", "like", "cook", "cooked", "add",
        "serve", "mix", "drain", "boil", "from", "recipe", "recipes", "healthy", "new", "more", "some", "any", "just", "only", "how", "when", "then", "one", "two",
        "de", "het", "een", "dit", "deze", "die", "mijn", "je", "jouw", "onze", "beste", "lekkerste", "snelle", "makkelijke", "met", "en", "van", "voor", "op", "in",
        "ik", "jij", "is", "zijn", "maak", "recept", "minute", "minutes", "min", "per", "all", "every", "most", "such", "very", "super", "really"
    ]

    /// The title to use: the given one when it already names the food, else a better one, else unchanged.
    public static func best(title: String, caption: String, ingredients: [Ingredient]) -> String {
        let foods = foodWords(ingredients)
        guard isWeak(title, foods: foods) else { return title }
        if let phrase = phrase(in: title + "\n" + caption, foods: foods) { return phrase }
        return namesFood(title, foods: foods) ? title : fromIngredients(ingredients) ?? title
    }

    /// Whether this recipe's name should be replaced (never one you typed, or one from a recipe website).
    public static func needsName(_ recipe: Recipe) -> Bool {
        recipe.isNamedByYou != true && ![.web, .manual].contains(recipe.platform) && isWeak(recipe.title, foods: foodWords(recipe.ingredients))
    }

    /// True when a title is a whole sentence, or talks ("My secret weeknight dinner") without naming food.
    /// A short name it doesn't know ("Crème brûlée") is left alone.
    static func isWeak(_ title: String, foods: Set<String>) -> Bool {
        let words = tokens(title)
        if words.isEmpty || words.count > 8 { return true }
        return !namesFood(title, foods: foods) && (words.count > 5 || words.contains { stops.contains($0) })
    }

    private static func namesFood(_ title: String, foods: Set<String>) -> Bool {
        tokens(title).contains { dishes.contains($0) || foods.contains(Highlighter.singular($0)) }
    }

    /// The last word of every ingredient, singular: "chicken breasts" → chicken, breast.
    static func foodWords(_ ingredients: [Ingredient]) -> Set<String> {
        Set(ingredients.flatMap { tokens($0.name) }.filter { $0.count > 2 && !stops.contains($0) && !DutchNames.skipped.contains($0) }.map(Highlighter.singular))
    }

    /// The best "<words> <dish>" in the text: "try this creamy garlic chicken pasta" → "Creamy garlic chicken pasta".
    static func phrase(in text: String, foods: Set<String>) -> String? {
        var best: (words: [String], score: Int)?
        for sentence in text.components(separatedBy: CharacterSet(charactersIn: ".!?\n,;:()|•–—")) {
            let words = tokens(sentence)
            for (index, word) in words.enumerated() where dishes.contains(word) {
                var start = index
                while start > 0, index - start < 4, !stops.contains(words[start - 1]), words[start - 1].count > 1 { start -= 1 }
                var found = Array(words[start...index])
                // "pasta with spinach"
                if index + 2 < words.count, ["with", "met"].contains(words[index + 1]), foods.contains(Highlighter.singular(words[index + 2])) {
                    found += words[(index + 1)...(index + 2)]
                }
                // Words that are also ingredients prove it's about this dish.
                let score = found.filter { foods.contains(Highlighter.singular($0)) }.count * 2 + min(found.count, 4)
                if found.count > 1, score > (best?.score ?? 0) { best = (found, score) }
            }
        }
        return best.map { sentenceCase($0.words.joined(separator: " ")) }
    }

    /// "Chicken with rice" from the first two ingredients that aren't seasoning.
    static func fromIngredients(_ ingredients: [Ingredient]) -> String? {
        let tiny: Set<IngredientUnit> = [.pinch, .dash, .teaspoon]
        let main = ingredients.filter { item in !ShoppingList.isPantry(item) && !(item.unit.map { tiny.contains($0) } ?? false) }
            .map { DutchNames.normalize($0.name).joined(separator: " ") }.filter { !$0.isEmpty }
        guard main.count >= 2 else { return nil }
        return sentenceCase("\(main[0]) with \(main[1])")
    }

    private static func tokens(_ text: String) -> [String] {
        text.lowercased().components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "'’-")).inverted).filter { !$0.isEmpty }
    }

    private static func sentenceCase(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
}
