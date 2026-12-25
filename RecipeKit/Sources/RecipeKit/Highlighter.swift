import Foundation

/// A piece of a step's text, marked when it names an ingredient.
public struct TextSegment: Equatable, Hashable, Sendable {
    public var text: String
    public var isIngredient: Bool

    public init(text: String, isIngredient: Bool) {
        self.text = text
        self.isIngredient = isIngredient
    }
}

/// Finds ingredient words inside a step so the app can colour them.
public enum Highlighter {
    /// Words that describe an ingredient but aren't the ingredient.
    static let stopWords: Set<String> = [
        "fresh", "large", "small", "medium", "big", "chopped", "diced", "minced", "sliced", "grated", "ground", "whole",
        "boneless", "skinless", "mixed", "finely", "roughly", "thinly", "cold", "warm", "hot", "ripe", "dried", "frozen", "cooked",
        "raw", "extra", "virgin", "of", "and", "or", "the", "a", "an", "to", "for", "with", "taste", "optional", "plus",
        "more", "some", "few", "good", "quality", "low", "fat", "free", "unsalted", "salted", "softened", "melted", "room",
        "temperature", "verse", "grote", "kleine", "gehakte", "gesneden", "geraspte", "fijngehakte", "en", "de", "het",
        "cup", "cups", "tbsp", "tsp", "g", "ml", "can", "cans", "clove", "cloves", "piece", "pieces", "pinch", "handful", "juice"
    ]

    /// The step split into plain and ingredient pieces. Joining all `text` gives the step back unchanged.
    public static func segments(step: String, ingredients: [Ingredient]) -> [TextSegment] {
        let terms = searchTerms(for: ingredients)
        guard !terms.isEmpty, !step.isEmpty else { return [TextSegment(text: step, isIngredient: false)] }

        let ns = step as NSString
        var taken: [NSRange] = []
        for term in terms {
            guard let regex = wholeWords([term]) else { continue }
            for match in regex.matches(in: step, range: NSRange(location: 0, length: ns.length)) {
                let r = match.range
                if !taken.contains(where: { NSIntersectionRange($0, r).length > 0 }) { taken.append(r) }
            }
        }
        guard !taken.isEmpty else { return [TextSegment(text: step, isIngredient: false)] }
        taken.sort { $0.location < $1.location }

        var result: [TextSegment] = []
        var cursor = 0
        for range in taken {
            if range.location > cursor {
                result.append(TextSegment(text: ns.substring(with: NSRange(location: cursor, length: range.location - cursor)), isIngredient: false))
            }
            result.append(TextSegment(text: ns.substring(with: range), isIngredient: true))
            cursor = range.location + range.length
        }
        if cursor < ns.length {
            result.append(TextSegment(text: ns.substring(from: cursor), isIngredient: false))
        }
        return result
    }

    /// Finds any of these terms as whole words, also with "s" or "es" behind them.
    static func wholeWords(_ terms: [String]) -> NSRegularExpression? {
        guard !terms.isEmpty else { return nil }
        let any = terms.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        return try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}])(?:"# + any + #")(?:es|s)?(?![\p{L}\p{N}])"#, options: [.caseInsensitive])
    }

    /// What to look for, longest first: the whole cleaned name ("tomato paste"), then its main word ("chicken").
    static func searchTerms(for ingredients: [Ingredient]) -> [String] {
        var terms = Set<String>()
        for ingredient in ingredients {
            let words = ingredient.name.lowercased()
                .components(separatedBy: CharacterSet.letters.inverted)
                .filter { $0.count > 1 && !stopWords.contains($0) }
            guard !words.isEmpty else { continue }
            terms.insert(words.joined(separator: " "))
            // The first real word is usually the thing ("chicken breasts"); the last often too ("mixed berries").
            for word in Set([words[0], words[words.count - 1]]) {
                terms.insert(word)
                terms.insert(singular(word))
            }
        }
        return terms.filter { $0.count >= 3 }.sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
    }

    /// "tomatoes" → "tomato", "berries" → "berry", "onions" → "onion". The search adds "s"/"es" back.
    static func singular(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("oes") || word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
        return word
    }
}
