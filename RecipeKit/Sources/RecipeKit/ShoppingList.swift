import Foundation

/// A supermarket whose own website Umbra can open on a product.
///
/// Umbra shows the shop's page inside the app instead of copying its products: prices and stock are always the
/// shop's own, and nothing breaks when a shop changes how its site works inside.
public enum Shop: String, Codable, CaseIterable, Identifiable, Sendable {
    case colruyt, albertHeijn, aldi, delhaize, lidl, carrefour

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .colruyt: return "Colruyt"
        case .albertHeijn: return "Albert Heijn"
        case .aldi: return "ALDI"
        case .delhaize: return "Delhaize"
        case .lidl: return "Lidl"
        case .carrefour: return "Carrefour"
        }
    }

    public static let defaults: [Shop] = [.colruyt, .albertHeijn, .aldi]

    /// The shop's search page (Belgium, Dutch) for a product.
    public func searchURL(for term: String) -> URL? {
        let page: (host: String, path: String, key: String)
        switch self {
        case .colruyt: page = ("www.colruyt.be", "/nl/producten", "searchTerm")
        case .albertHeijn: page = ("www.ah.be", "/zoeken", "query")
        case .aldi: page = ("www.aldi.be", "/zoekresultaten.html", "query")
        case .delhaize: page = ("www.delhaize.be", "/nl/shop/search", "q")
        case .lidl: page = ("www.lidl.be", "/q/nl-BE/search", "q")
        case .carrefour: page = ("www.carrefour.be", "/nl/search", "q")
        }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = page.host
        parts.path = page.path
        parts.queryItems = [URLQueryItem(name: page.key, value: term)]
        return parts.url
    }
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

    /// Words for a shop's search box: "selder (selderij), fijn" → "selder".
    public var searchTerm: String {
        var text = name
        for stop in ["(", ",", "/", " of ", " or "] { if let cut = text.range(of: stop) { text = String(text[..<cut.lowerBound]) } }
        return text.split(separator: " ").prefix(4).joined(separator: " ")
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

    /// The list as text, to send to someone.
    public static func text(_ list: [ShoppingItem]) -> String {
        list.filter { !$0.done }.map { ["-", $0.amountText, $0.name].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: "\n")
    }
}
