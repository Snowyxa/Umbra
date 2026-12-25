import Foundation

/// Splits one flat ingredient list into parts ("For the sauce", "For the bread") when the steps clearly say so.
/// Careful on purpose: an ingredient only moves to a part when every step that uses it belongs to that part.
/// Anything unsure (salt, oil, an ingredient used twice) stays in the main list at the top.
public enum IngredientGrouper {
    /// Words that name a part of a meal.
    public static let partWords: Set<String> = [
        "sauce", "dressing", "marinade", "dough", "bread", "flatbread", "naan", "topping", "toppings", "filling",
        "glaze", "crust", "batter", "frosting", "icing", "crumble", "salsa", "dip", "slaw", "pickle", "pickles",
        "gravy", "rub", "coating", "breading", "base", "broth", "rice", "noodles", "chicken", "beef", "steak",
        "salmon", "fish", "tofu", "salad", "veggies", "vegetables", "garnish", "seasoning", "paste", "curry",
        "drizzle", "cream", "mayo", "aioli", "chutney", "pesto", "tortillas", "wraps", "buns", "meatballs",
        "saus", "deeg", "vulling", "beslag", "glazuur", "kip", "rijst", "brood"
    ]

    /// Part words that are a heading even alone on a line (unlike "Chicken" or "Rice", which are often the ingredient).
    public static let headingOnlyWords: Set<String> = [
        "sauce", "dressing", "marinade", "dough", "topping", "toppings", "filling", "glaze", "crust", "batter", "frosting",
        "icing", "crumble", "slaw", "gravy", "rub", "coating", "breading", "garnish", "seasoning", "drizzle",
        "saus", "deeg", "vulling", "beslag", "glazuur"
    ]

    /// The sections to show, and whether Umbra made the split itself.
    public static func sections(for recipe: Recipe) -> (sections: [IngredientSection], guessed: Bool) {
        let original = recipe.sections
        // The recipe already has its own groups: always keep them.
        if original.count > 1 || original.contains(where: { !($0.title ?? "").isEmpty }) { return (original, false) }
        let items = recipe.ingredients
        guard items.count >= 4, recipe.steps.count >= 2 else { return (original, false) }

        // Which part each step is about (nil = not clearly one part).
        var stepParts: [String?] = []
        var sticky: String?
        for step in recipe.steps {
            if let header = headerOnly(step) {
                sticky = header
                stepParts.append(nil)
                continue
            }
            stepParts.append(part(of: step) ?? sticky)
        }
        guard stepParts.contains(where: { $0 != nil }) else { return (original, false) }

        // Each ingredient goes to a part only if all the steps that use it are in that part.
        var order: [String] = []
        var groups: [String: [Ingredient]] = [:]
        var main: [Ingredient] = []
        for item in items {
            var found: Set<String?> = []
            // One search per ingredient, used for every step: this runs each time the page is drawn.
            let search = Highlighter.wholeWords(Highlighter.searchTerms(for: [item]))
            for (index, step) in recipe.steps.enumerated() {
                let all = NSRange(location: 0, length: (step as NSString).length)
                if search?.firstMatch(in: step, range: all) != nil { found.insert(stepParts[index]) }
            }
            if found.count == 1, let only = found.first, let name = only {
                if groups[name] == nil { order.append(name) }
                groups[name, default: []].append(item)
            } else {
                main.append(item)
            }
        }

        // Only worth it when a real part came out and something is left on top.
        let real = order.filter { (groups[$0]?.count ?? 0) >= 2 }
        guard !real.isEmpty, !main.isEmpty || order.count >= 2 else { return (original, false) }
        // Parts with a single item go back to the top; they're too thin to be sure.
        for name in order where (groups[name]?.count ?? 0) < 2 { main += groups[name] ?? [] }
        main = items.filter { item in main.contains(where: { $0.id == item.id }) }

        var result: [IngredientSection] = []
        if !main.isEmpty { result.append(IngredientSection(id: original.first?.id ?? UUID(), items: main)) }
        for name in real {
            result.append(IngredientSection(id: stableID(recipe.id, name), title: "For the " + name, items: groups[name] ?? []))
        }
        return (result, true)
    }

    /// The part a step starts with: "Sauce: whisk…", "To make the dough, mix…", "Meanwhile, make the garlic sauce…".
    static func part(of step: String) -> String? {
        var text = step.lowercased().trimmingCharacters(in: .whitespaces)
        // Drop a leading "Meanwhile," / "Then," so the real start is checked.
        for lead in ["meanwhile", "in the meantime", "then", "next", "now", "first", "while that cooks", "while it bakes",
                     "while that bakes", "while it cooks", "while the", "once done", "after that"] where text.hasPrefix(lead) {
            if let comma = text.firstIndex(of: ",") { text = String(text[text.index(after: comma)...]).trimmingCharacters(in: .whitespaces) }
            break
        }
        let head = text.split(separator: " ").prefix(9).joined(separator: " ")
        let ns = head as NSString
        let all = NSRange(location: 0, length: ns.length)
        // "Sauce: …", "The garlic sauce – …", "For the dough - …"
        if let regex = try? NSRegularExpression(pattern: #"^(?:for )?(?:the |your )?([a-zà-ÿ' -]{2,40}?)\s*(?::|–|—| - )"#),
           let match = regex.firstMatch(in: head, range: all) {
            let words = ns.substring(with: match.range(at: 1)).split(separator: " ").map(String.init)
            if (1...3).contains(words.count), let last = words.last, partWords.contains(last),
               let first = words.first, !verbs.contains(first) {
                return words.joined(separator: " ")
            }
        }
        // "To make the sauce, …", "Make the garlic sauce by …", "For the dough, …", "Prepare the marinade."
        let starts = #"^(?:to make|make|making|prepare|preparing|for|start with|start on|assemble|voor|maak)\s+(?:the|your|a|an|de|het)\s+"#
        if let regex = try? NSRegularExpression(pattern: starts + #"([a-zà-ÿ'-]+(?: [a-zà-ÿ'-]+){0,2})"#),
           let match = regex.firstMatch(in: head, range: all) {
            let words = ns.substring(with: match.range(at: 1)).split(separator: " ").map(String.init)
            if let index = words.firstIndex(where: partWords.contains) {
                return words[...index].joined(separator: " ")
            }
        }
        return nil
    }

    static let verbs: Set<String> = ["cook", "make", "add", "mix", "bake", "fry", "boil", "serve", "stir", "pour", "season",
                                     "grill", "roast", "toss", "cut", "slice", "chop", "heat", "warm", "top", "spread"]

    /// A step that is only a heading, like "For the dough:" or "Sauce".
    static func headerOnly(_ step: String) -> String? {
        let raw = step.trimmingCharacters(in: .whitespaces)
        let trimmed = raw.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":.–-")))
        let words = trimmed.lowercased().split(separator: " ").map(String.init)
        // Only "For the dough" or "Dough:" style lines, never a short step like "Make the sauce."
        guard raw.hasSuffix(":") || ["for", "voor"].contains(words.first ?? "") else { return nil }
        guard (1...5).contains(words.count), let last = words.last, partWords.contains(last) else { return nil }
        let rest = words.drop(while: { ["for", "the", "your", "voor", "de", "het"].contains($0) })
        return rest.isEmpty ? nil : rest.joined(separator: " ")
    }

    /// The same section ID every time for the same recipe and part, so ticked-off ingredients and animations stay put.
    static func stableID(_ recipe: UUID, _ name: String) -> UUID {
        var bytes = Array(withUnsafeBytes(of: recipe.uuid) { Array($0) })
        for (index, byte) in name.utf8.enumerated() { bytes[index % 16] ^= byte &+ UInt8(truncatingIfNeeded: index) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }
}
