import Foundation

/// A recipe found in a page's `<script type="application/ld+json">` block (schema.org Recipe).
public struct JSONLDRecipe: Equatable, Hashable, Sendable {
    public var draft: RecipeDraft
    public var description: String?
    public var author: String?
    public var imageURL: URL?

    public init(draft: RecipeDraft, description: String? = nil, author: String? = nil, imageURL: URL? = nil) {
        self.draft = draft
        self.description = description
        self.author = author
        self.imageURL = imageURL
    }
}

/// Reads schema.org Recipe data from recipe websites.
public enum JSONLDRecipeExtractor {
    /// No recipe has more ingredients or steps than this. A page that does would only fill the phone.
    static let maximumLines = 300

    public static func extract(_ html: String) -> JSONLDRecipe? {
        let blocks = HTMLText.allMatches(#"<script[^>]*type\s*=\s*["']application/ld\+json["'][^>]*>([\s\S]*?)</script>"#, in: html)
        for block in blocks {
            let text = block.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = text.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                  let recipe = findRecipe(in: json) else { continue }
            return read(recipe)
        }
        return nil
    }

    /// Looks through arrays, `@graph` and nesting for an object whose `@type` is (or includes) "Recipe".
    static func findRecipe(in json: Any) -> [String: Any]? {
        if let array = json as? [Any] {
            for item in array { if let found = findRecipe(in: item) { return found } }
            return nil
        }
        guard let object = json as? [String: Any] else { return nil }
        if isRecipe(object["@type"]) { return object }
        if let graph = object["@graph"], let found = findRecipe(in: graph) { return found }
        if let main = object["mainEntity"], let found = findRecipe(in: main) { return found }
        return nil
    }

    static func isRecipe(_ type: Any?) -> Bool {
        if let s = type as? String { return s.lowercased().hasSuffix("recipe") }
        if let list = type as? [Any] { return list.contains { isRecipe($0) } }
        return false
    }

    static func read(_ object: [String: Any]) -> JSONLDRecipe {
        let title = text(object["name"]) ?? text(object["headline"]) ?? "Untitled recipe"
        let lines = strings(object["recipeIngredient"] ?? object["ingredients"])
        let items = lines.prefix(maximumLines).compactMap { IngredientParser.parse(HTMLText.decodeEntities(String($0.prefix(500)))) }
        let steps = instructions(object["recipeInstructions"])
        let draft = RecipeDraft(
            title: HTMLText.decodeEntities(String(title.prefix(300))),
            servings: servings(object["recipeYield"]),
            prepMinutes: object["prepTime"].flatMap { duration($0 as? String) },
            cookMinutes: object["cookTime"].flatMap { duration($0 as? String) } ?? cookFromTotal(object),
            sections: items.isEmpty ? [] : [IngredientSection(items: items)],
            steps: Array(steps.prefix(maximumLines))
        )
        return JSONLDRecipe(draft: draft,
                            description: text(object["description"]).map(HTMLText.decodeEntities),
                            author: person(object["author"]),
                            imageURL: image(object["image"]))
    }

    /// When only prep and total are given, cook = total − prep.
    static func cookFromTotal(_ object: [String: Any]) -> Int? {
        guard let total = duration(object["totalTime"] as? String) else { return nil }
        let prep = duration(object["prepTime"] as? String) ?? 0
        return total > prep ? total - prep : nil
    }

    // MARK: - Field readers

    static func text(_ value: Any?) -> String? {
        if let s = value as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let list = value as? [Any] { return list.lazy.compactMap { text($0) }.first }
        if let object = value as? [String: Any] { return text(object["name"] ?? object["text"] ?? object["@value"]) }
        return nil
    }

    static func strings(_ value: Any?) -> [String] {
        if let list = value as? [Any] { return list.compactMap { text($0) }.filter { !$0.isEmpty } }
        if let s = value as? String { return s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        return []
    }

    /// Steps from a string, a list of strings, HowToStep objects or HowToSection groups.
    static func instructions(_ value: Any?) -> [String] {
        if let s = value as? String {
            let plain = HTMLText.plainText(String(s.prefix(50_000)))
            let lines = plain.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return lines.count == 1 && plain.count > 160 ? CaptionParser.sentences(plain) : lines
        }
        if let list = value as? [Any] { return list.prefix(maximumLines).flatMap { instructions($0) } }
        if let object = value as? [String: Any] {
            if let items = object["itemListElement"] { return instructions(items) }
            if let t = object["text"] as? String { return [HTMLText.plainText(String(t.prefix(50_000)))].filter { !$0.isEmpty } }
            if let n = object["name"] as? String { return [HTMLText.plainText(String(n.prefix(50_000)))].filter { !$0.isEmpty } }
        }
        return []
    }

    static func servings(_ value: Any?) -> Int? {
        // The page can say any number: one too big for an Int would close the app.
        if let n = value as? Int { return (1..<1000).contains(n) ? n : nil }
        if let d = value as? Double { return d >= 1 && d < 1000 ? Int(d) : nil }
        if let list = value as? [Any] { return list.lazy.compactMap { servings($0) }.first }
        if let s = value as? String {
            return HTMLText.firstMatch(#"(\d{1,3})"#, in: s).flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
        }
        return nil
    }

    /// ISO 8601 durations like "PT1H30M" or "P0DT45M" in minutes.
    public static func duration(_ value: String?) -> Int? {
        guard let upper = value.map({ String($0.prefix(40)).uppercased() }), upper.hasPrefix("P") else { return nil }
        func part(_ letter: String, after marker: String? = nil) -> Double {
            var scope = upper
            if let marker, let range = upper.range(of: marker) { scope = String(upper[range.upperBound...]) }
            else if marker != nil { return 0 }
            return HTMLText.firstMatch(#"(\d+(?:\.\d+)?)"# + letter, in: scope).flatMap { Double($0) } ?? 0
        }
        let days = upper.contains("T") ? (HTMLText.firstMatch(#"P(\d+)D"#, in: upper).flatMap { Double($0) } ?? 0) : part("D")
        let hours = part("H", after: "T")
        let minutes = part("M", after: "T")
        let total = days * 1440 + hours * 60 + minutes
        return total > 0 && total < 1_000_000 ? Int(total.rounded()) : nil
    }

    static func person(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let list = value as? [Any] { return list.lazy.compactMap { person($0) }.first }
        if let object = value as? [String: Any] { return object["name"] as? String }
        return nil
    }

    static func image(_ value: Any?) -> URL? {
        if let s = value as? String { return URL(string: s) }
        if let list = value as? [Any] { return list.lazy.compactMap { image($0) }.first }
        if let object = value as? [String: Any] { return image(object["url"] ?? object["contentUrl"]) }
        return nil
    }
}
