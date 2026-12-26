import Foundation

/// The three supermarkets the shopping list knows.
public enum Shop: String, CaseIterable, Identifiable, Sendable {
    case colruyt, albertHeijn, aldi

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .colruyt: return "Colruyt"
        case .albertHeijn: return "Albert Heijn"
        case .aldi: return "ALDI"
        }
    }

    /// Where you can usually find something, from its Dutch shop name. Works offline.
    ///
    /// The shops don't share what's on their shelves, so this is what such a shop normally sells, not today's stock:
    /// everyday things are in all three, and a small shop like ALDI rarely has the special ones.
    /// Empty = Umbra doesn't know the word, and says so.
    public static func usuallySelling(_ name: String) -> [Shop] {
        let word = key(name)
        if special.contains(word) { return [.colruyt, .albertHeijn] }
        return known.contains(word) ? allCases : []
    }

    /// "slagroom (room 35%)" and "Slagroom" are the same thing on the shelf.
    private static func key(_ name: String) -> String {
        let text = name.prefix { $0 != "(" && $0 != "," }
        return RecipeBox.fold(String(text)).trimmingCharacters(in: .whitespaces)
    }

    private static let known: Set<String> = Set(DutchNames.table.values.flatMap { $0.split(separator: "|") }.map { key(String($0)) })

    /// Known words that a small shop usually doesn't have.
    static let special: Set<String> = Set([
        "bimi", "portobello", "oesterzwam", "oesterzwammen", "kalamata-olijf", "kalamata-olijven", "citroengras", "mierikswortel",
        "waterkers", "artisjok", "artisjokken", "pastinaak", "pastinaken", "raap", "rapen", "knolselder", "savooiekool", "Chinese kool",
        "paksoi", "shiitake", "taugé", "dragon", "salie", "zoutvlokken", "steranijs", "piment", "kardemom", "venkelzaad", "mosterdzaad",
        "korianderzaad", "komijnzaad", "za'atar", "sumak", "saffraan", "vanillestokje", "vanillestokjes", "garam masala", "rode currypasta",
        "groene currypasta", "currypasta", "lamsgehakt", "kalfsvlees", "kalkoengehakt", "kippengehakt", "flank steak", "buikspek",
        "varkensschouder", "zeebaars", "schelvis", "inktvis", "sint-jakobsvrucht", "sint-jakobsvruchten", "krab", "ghee", "burrata",
        "pecorino", "speltmeel", "rijstmeel", "havermeel", "kokosmeel", "aardappelzetmeel", "broodbloem", "verse gist", "kokosbloesemsuiker",
        "melasse", "sushirijst", "wilde rijst", "parelgort", "orzo", "udon", "ramennoedels", "rijstnoedels", "eiernoedels", "maïstortilla",
        "maïstortilla's", "panko", "filodeeg", "cannellinibonen", "boterboon", "boterbonen", "edamame", "stevige tofu", "tempeh",
        "San Marzano-tomaten", "geroosterde sesamolie", "sesamolie", "avocado-olie", "koolzaadolie", "rijstazijn", "tamari", "vissaus",
        "oestersaus", "hoisinsaus", "gochujang", "miso", "misopasta", "mirin", "sake", "worcestershiresaus", "Japanse mayonaise",
        "harissa", "tahin", "amandelpasta", "liquid smoke", "macadamianoot", "macadamianoten", "pecannoot", "pecannoten", "zwart sesamzaad",
        "wit sesamzaad", "hennepzaad", "kokosvlokken", "matcha", "wei-eiwit", "edelgistvlokken", "medjool dadel", "medjool dadels",
        "granaatappelpit", "granaatappelpitjes", "teriyakisaus", "sriracha"
    ].map(key))
}

/// One line on the shopping list.
public struct ShoppingItem: Codable, Equatable, Identifiable, Hashable, Sendable {
    public struct Amount: Codable, Equatable, Hashable, Sendable {
        public var quantity: Double
        public var unit: IngredientUnit?
        public init(quantity: Double, unit: IngredientUnit?) {
            self.quantity = quantity
            self.unit = unit
        }
    }

    public var id: UUID
    /// What it's called in the shop.
    public var name: String
    /// The recipe's own word, when that's different.
    public var original: String?
    /// One per unit: "200 g" and "2 pieces" can't be added up.
    public var amounts: [Amount]
    /// The recipes it's for.
    public var recipes: [String]
    public var done: Bool

    public init(id: UUID = UUID(), name: String, original: String? = nil, amounts: [Amount] = [], recipes: [String] = [], done: Bool = false) {
        self.id = id
        self.name = name
        self.original = original
        self.amounts = amounts
        self.recipes = recipes
        self.done = done
    }

    public var amountText: String {
        amounts.map { Ingredient(quantity: $0.quantity, unit: $0.unit, name: "").amountText() }.filter { !$0.isEmpty }.joined(separator: " + ")
    }
}

public enum ShoppingList {
    /// Things most kitchens have: not ticked by default when you add a recipe.
    static let pantry: Set<String> = [
        "salt", "pepper", "black pepper", "salt and pepper", "sea salt", "oil", "olive oil", "sugar", "flour",
        "zout", "peper", "zwarte peper", "peper en zout", "olie", "olijfolie", "suiker", "bloem"
    ]

    public static func isPantry(_ ingredient: Ingredient) -> Bool {
        let words = RecipeBox.fold(ingredient.name)
        return pantry.contains(words) || isWater(words)
    }

    private static func isWater(_ words: String) -> Bool { ["water", "cold water", "warm water", "hot water", "boiling water", "ice"].contains(words) }

    /// Adds ingredients, already scaled to your servings. The same product goes on one line with the amounts added up.
    public static func adding(_ ingredients: [Ingredient], from recipe: String?, to list: [ShoppingItem],
                              shopName: (Ingredient) -> String?) -> [ShoppingItem] {
        var result = list
        for ingredient in ingredients where !isWater(RecipeBox.fold(ingredient.name)) {
            let name = shopName(ingredient) ?? ingredient.name
            var amount: ShoppingItem.Amount?
            if let quantity = ingredient.quantityHigh ?? ingredient.quantity {
                let metric = ingredient.unit.map { UnitConverter.convert(quantity, $0, to: .metric) }
                amount = .init(quantity: metric?.0 ?? quantity, unit: metric?.1)
            }
            // Ticked lines are already in the basket: new needs get a new line.
            if let index = result.firstIndex(where: { !$0.done && RecipeBox.fold($0.name) == RecipeBox.fold(name) }) {
                if let amount {
                    if let same = result[index].amounts.firstIndex(where: { $0.unit == amount.unit }) {
                        result[index].amounts[same].quantity += amount.quantity
                    } else {
                        result[index].amounts.append(amount)
                    }
                }
                if let recipe, !result[index].recipes.contains(recipe) { result[index].recipes.append(recipe) }
            } else {
                result.append(ShoppingItem(name: name, original: name.lowercased() == ingredient.name.lowercased() ? nil : ingredient.name,
                                           amounts: amount.map { [$0] } ?? [], recipes: recipe.map { [$0] } ?? []))
            }
        }
        return result
    }

    /// A line you typed yourself: "2 paprika's", "500 g gehakt", "melk".
    public static func adding(typed text: String, to list: [ShoppingItem]) -> [ShoppingItem] {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return list }
        return adding([IngredientParser.parse(clean) ?? Ingredient(name: clean)], from: nil, to: list) { _ in nil }
    }
}
