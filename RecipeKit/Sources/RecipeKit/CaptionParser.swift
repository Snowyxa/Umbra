import Foundation

/// A recipe read from text, before it is saved.
public struct RecipeDraft: Equatable, Hashable, Sendable {
    public var title: String
    public var servings: Int?
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var sections: [IngredientSection]
    public var steps: [String]

    public init(title: String, servings: Int? = nil, prepMinutes: Int? = nil, cookMinutes: Int? = nil,
                sections: [IngredientSection] = [], steps: [String] = []) {
        self.title = title
        self.servings = servings
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.sections = sections
        self.steps = steps
    }

    /// No ingredients and no steps.
    public var isEmpty: Bool { sections.allSatisfy { $0.items.isEmpty } && steps.isEmpty }

    public var ingredientCount: Int { sections.reduce(0) { $0 + $1.items.count } }
}

/// Turns a social caption into a recipe without AI: headers, numbered steps and ingredient-shaped lines.
public enum CaptionParser {
    static let ingredientHeaders = ["ingredients", "ingredient", "ingrediënten", "ingredienten", "you'll need", "you will need",
                                    "what you need", "what you'll need", "shopping list", "nodig", "wat heb je nodig", "benodigdheden"]
    static let stepHeaders = ["method", "instructions", "directions", "steps", "how to make it", "how to make", "preparation",
                              "bereiding", "werkwijze", "instructies", "how to", "recipe steps"]
    static let noise = ["follow", "save this", "save for later", "share this", "link in bio", "comment", "tag a friend",
                        "like for more", "turn on notifications", "subscribe", "volg", "bewaar"]

    public static func parse(_ caption: String) -> RecipeDraft {
        let lines = caption
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { stripInlineNoise($0).trimmingCharacters(in: .whitespaces) }

        let title = findTitle(in: lines)
        let servings = findServings(in: caption)
        let (prep, cook) = findTimes(in: caption)

        enum Mode { case none, ingredients, steps }
        var mode = Mode.none
        var sections: [IngredientSection] = []
        var current = IngredientSection(items: [])
        var steps: [String] = []
        var loose: [String] = []
        var sawHeader = false

        func closeSection() {
            if !current.items.isEmpty { sections.append(current) }
            current = IngredientSection(items: [])
        }

        for (index, raw) in lines.enumerated() {
            let line = IngredientParser.clean(raw)
            // Check the raw line too: cleaning strips the "#" off a hashtag line.
            let rawTrimmed = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !isNoise(line), !isNoise(rawTrimmed) else { continue }
            let key = headerKey(line)

            if ingredientHeaders.contains(key) || key.hasPrefix("ingredients") || key.hasPrefix("ingrediënten") {
                closeSection()
                mode = .ingredients
                sawHeader = true
                // "Ingredients: 2 eggs, 100g flour" on one line.
                if let inline = afterColon(line) { addInline(inline, to: &current) }
                continue
            }
            if stepHeaders.contains(key) {
                closeSection()
                mode = .steps
                sawHeader = true
                if let inline = afterColon(line), !inline.isEmpty { steps.append(inline) }
                continue
            }
            if case let (_, text)? = numberedStep(raw) {
                // A numbered line is a step, unless it is clearly an ingredient inside the list.
                // "1. 200g flour" inside an ingredient list is an ingredient, not a step.
                if mode == .ingredients, IngredientParser.looksLikeIngredient(text, requireAmount: true), !isInstruction(text) {
                    if let item = IngredientParser.parse(text) { current.items.append(item) }
                    continue
                }
                closeSection()
                // A "For the dough:" heading right before the first numbered line belongs to the list.
                if mode == .none, steps.isEmpty, let last = loose.last, subHeader(last) != nil {
                    loose.removeLast()
                    steps.append(last)
                }
                mode = .steps
                steps.append(text)
                continue
            }

            switch mode {
            case .ingredients:
                if let sub = subHeader(line) ?? partHeader(line, next: nextLine(after: index, in: lines)) {
                    closeSection()
                    current.title = sub
                } else if IngredientParser.looksLikeIngredient(line), let item = IngredientParser.parse(line) {
                    current.items.append(item)
                } else if line.count > 25 {
                    // A sentence after the list: the steps have started.
                    closeSection()
                    mode = .steps
                    steps.append(line)
                }
            case .steps:
                if subHeader(line) != nil, steps.isEmpty == false {
                    // Kept for now: rescueIngredients turns it into a section title or drops it.
                    steps.append(line)
                } else if line != title {
                    if let last = steps.last, startsLowercase(line), !last.hasSuffix(".") {
                        steps[steps.count - 1] = last + " " + line
                    } else {
                        steps.append(line)
                    }
                }
            case .none:
                loose.append(line)
            }
        }
        closeSection()

        // No headers at all: lines with an amount are ingredients, longer sentences are steps.
        if !sawHeader {
            var items: [Ingredient] = []
            var looseSteps: [String] = []
            for line in loose where line != title {
                if IngredientParser.looksLikeIngredient(line, requireAmount: true), let item = IngredientParser.parse(line) {
                    items.append(item)
                } else if line.count > 30, line.split(separator: " ").count > 5, !items.isEmpty || !looseSteps.isEmpty || isInstruction(line) {
                    looseSteps.append(line)
                }
            }
            if !items.isEmpty { sections.insert(IngredientSection(items: items), at: 0) }
            if steps.isEmpty { steps = looseSteps }
        }

        // Captions without an "Ingredients" heading often list the amounts where the steps go.
        let rescued = rescueIngredients(from: steps)
        if rescued.moved >= 2 {
            sections += rescued.sections
            steps = rescued.steps
        } else {
            // Headings like "For the sauce:" aren't steps on their own.
            steps = steps.filter { subHeader($0) == nil }
        }

        // A one-paragraph method: split it into sentences.
        if steps.count == 1, steps[0].count > 160 {
            steps = sentences(steps[0])
        }

        return RecipeDraft(title: title, servings: servings, prepMinutes: prep, cookMinutes: cook,
                           sections: sections, steps: steps)
    }

    // MARK: - Title

    static func findTitle(in lines: [String]) -> String {
        for raw in lines {
            var line = cleanTitle(beforeEmoji(raw))
            guard line.count >= 3 else { continue }
            let key = headerKey(line)
            if ingredientHeaders.contains(key) || stepHeaders.contains(key) || isNoise(line) { continue }
            // "Serves 4" or "Prep 10 min" is not a title.
            if line.count < 30, findServings(in: line) != nil || findTimes(in: line).prep != nil || findTimes(in: line).cook != nil { continue }
            if IngredientParser.looksLikeIngredient(raw, requireAmount: true), numberedStep(raw) == nil,
               line.first?.isNumber == true, line.count < 30 { continue }
            // Keep the part before a sentence break or a colon.
            for separator in [". ", "! ", "? ", " | ", ": ", " - ", " – "] {
                if let range = line.range(of: separator), line.distance(from: line.startIndex, to: range.lowerBound) >= 6 {
                    line = String(line[..<range.lowerBound])
                }
            }
            line = line.trimmingCharacters(in: CharacterSet(charactersIn: " .!:-–"))
            if line.count > 60 {
                let cut = line.prefix(60)
                line = String(cut[..<(cut.lastIndex(of: " ") ?? cut.endIndex)])
            }
            if line.count >= 3 { return line }
        }
        return "Untitled recipe"
    }

    /// The first part of a line that has words, cut at emoji: "Lemon pasta 🍋 so easy" → "Lemon pasta ".
    static func beforeEmoji(_ text: String) -> String {
        var parts: [String] = [""]
        for scalar in text.unicodeScalars {
            if scalar.properties.isEmojiPresentation || (scalar.properties.isEmoji && scalar.value > 0x2000) {
                if !(parts.last ?? "").isEmpty { parts.append("") }
            } else if scalar.value != 0xFE0F && scalar.value != 0x200D {
                parts[parts.count - 1].unicodeScalars.append(scalar)
            }
        }
        return parts.first { $0.filter(\.isLetter).count >= 3 } ?? text
    }

    /// Strips emoji, hashtags and @mentions from a title line.
    public static func cleanTitle(_ text: String) -> String {
        var s = HTMLText.replace(text, #"[#@][\p{L}\p{N}_.]+"#, "")
        s = String(s.unicodeScalars.filter { scalar in
            !(scalar.properties.isEmojiPresentation || (scalar.properties.isEmoji && scalar.value > 0x2000)) && scalar.value != 0xFE0F && scalar.value != 0x200D
        }.map(Character.init))
        return s.split(separator: " ").joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–:|"))
    }

    // MARK: - Servings and times

    public static func findServings(in text: String) -> Int? {
        let patterns = [
            #"(?:serves|servings?|portions?|yield|makes|porties|personen)\s*(?:[:\-]\s*)?(\d{1,2})"#,
            #"(\d{1,2})\s*(?:servings|portions|porties|people|persons|personen)"#,
            #"\bfor\s+(\d{1,2})\b(?!\s*(?:min|mins|minutes|hour|hours|hr|hrs|sec|seconds|uur|°|degrees))"#,
            #"\bvoor\s+(\d{1,2})\s*(?:personen|pers)"#
        ]
        for pattern in patterns {
            if let value = HTMLText.firstMatch(pattern, in: text).flatMap { Int($0) }, (1...40).contains(value) { return value }
        }
        return nil
    }

    public static func findTimes(in text: String) -> (prep: Int?, cook: Int?) {
        func minutes(after words: String) -> Int? {
            // Never two `\s*` in a row: a long run of spaces would then take minutes.
            let pattern = #"(?:"# + words + #")\s*(?:time\s*)?(?:[:\-]\s*)?(\d+(?:[.,]\d+)?)\s*(h|hr|hrs|hour|hours|uur|m|min|mins|minutes|minuten)\b(?:\s*(\d+)\s*(?:m|min|mins|minutes|minuten)\b)?"#
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
            let ns = text as NSString
            guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
            let number = Double(ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: ".")) ?? 0
            let unit = ns.substring(with: match.range(at: 2)).lowercased()
            var total = unit.hasPrefix("h") || unit == "uur" ? number * 60 : number
            if match.range(at: 3).location != NSNotFound, let extra = Double(ns.substring(with: match.range(at: 3))) { total += extra }
            return total > 0 && total < 1_000_000 ? Int(total.rounded()) : nil
        }
        let prep = minutes(after: "prep|preparation|voorbereiding|prep tijd")
        let cook = minutes(after: "cook|cooking|bake|baking|kooktijd|oven|bereidingstijd")
        return (prep, cook)
    }

    // MARK: - Line kinds

    /// Lowercased header text without trailing colon or emoji: "🛒 Ingredients:" → "ingredients".
    static func headerKey(_ line: String) -> String {
        let cleaned = cleanTitle(line).lowercased()
        var key = cleaned
        if let colon = key.firstIndex(of: ":") { key = String(key[..<colon]) }
        key = key.trimmingCharacters(in: CharacterSet(charactersIn: " :.-–*").union(.whitespaces))
        // "Ingredients (serves 4)" → "ingredients".
        if let bracket = key.firstIndex(of: "(") { key = String(key[..<bracket]).trimmingCharacters(in: .whitespaces) }
        return key
    }

    static func afterColon(_ line: String) -> String? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let rest = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return rest.isEmpty ? nil : rest
    }

    static func addInline(_ text: String, to section: inout IngredientSection) {
        for part in text.components(separatedBy: CharacterSet(charactersIn: ",;")) {
            if let item = IngredientParser.parse(part) { section.items.append(item) }
        }
    }

    /// Pulls ingredient lines (and their "For the sauce:" headings) out of a list of steps.
    /// Returns how many ingredients moved, so callers only use it when it clearly found a list.
    static func rescueIngredients(from steps: [String]) -> (sections: [IngredientSection], steps: [String], moved: Int) {
        var sections: [IngredientSection] = []
        var current = IngredientSection(items: [])
        var kept: [String] = []
        var moved = 0
        var inList = false

        func close() {
            if !current.items.isEmpty { sections.append(current) }
            current = IngredientSection(items: [])
        }
        func looksLikeAmountLine(_ line: String) -> Bool {
            line.count <= 80 && !isInstruction(line) && IngredientParser.looksLikeIngredient(line, requireAmount: true)
        }

        for (index, step) in steps.enumerated() {
            let next = index + 1 < steps.count ? steps[index + 1] : nil
            if let title = subHeader(step) {
                // A heading over amounts starts a section; a heading over the method is dropped.
                if let next, looksLikeAmountLine(next) {
                    close()
                    current.title = title
                    inList = true
                }
                continue
            }
            if looksLikeAmountLine(step), let item = IngredientParser.parse(step) {
                current.items.append(item)
                moved += 1
                inList = true
                continue
            }
            // "Salt to taste" inside a list of amounts.
            if inList, step.count <= 40, !isInstruction(step), !step.hasSuffix("."),
               IngredientParser.looksLikeIngredient(step), let item = IngredientParser.parse(step) {
                current.items.append(item)
                moved += 1
                continue
            }
            inList = false
            kept.append(step)
        }
        close()
        return (sections, kept, moved)
    }

    /// A heading without a colon, like "SAUCE" or "Garlic sauce", when the next line is an ingredient with an amount.
    static func partHeader(_ line: String, next: String?) -> String? {
        guard let next, IngredientParser.parse(next)?.quantity != nil else { return nil }
        let trimmed = cleanTitle(line).trimmingCharacters(in: CharacterSet(charactersIn: ":.- "))
        guard !trimmed.isEmpty, trimmed.count <= 30, trimmed.rangeOfCharacter(from: .decimalDigits) == nil else { return nil }
        let words = trimmed.split(separator: " ")
        guard words.count <= 3 else { return nil }
        let letters = trimmed.filter(\.isLetter)
        let allCaps = letters.count >= 3 && letters == letters.uppercased()
        let lastWord = words.last.map { $0.lowercased() } ?? ""
        guard allCaps || IngredientGrouper.partWords.contains(lastWord) else { return nil }
        // "Chicken" alone in an ingredient list is usually the ingredient; only treat it as a heading in capitals.
        if !allCaps, words.count == 1, !IngredientGrouper.headingOnlyWords.contains(lastWord) { return nil }
        let lower = trimmed.lowercased()
        // "Soy sauce" with no amount is an ingredient, not a heading.
        if !allCaps, DutchNames.lookup(lower) != nil { return nil }
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }

    static func nextLine(after index: Int, in lines: [String]) -> String? {
        lines[(index + 1)...].lazy.map(IngredientParser.clean).first { !$0.isEmpty }
    }

    /// "For the sauce:", "Sauce:", "Voor de saus:" → the title.
    static func subHeader(_ line: String) -> String? {
        let trimmed = cleanTitle(line)
        let lower = trimmed.lowercased()
        let hasColon = trimmed.hasSuffix(":")
        let isFor = lower.hasPrefix("for the ") || lower.hasPrefix("for ") || lower.hasPrefix("voor de ") || lower.hasPrefix("voor ")
        guard hasColon || (isFor && trimmed.split(separator: " ").count <= 5) else { return nil }
        guard trimmed.count <= 40, IngredientParser.parse(trimmed)?.quantity == nil else { return nil }
        var title = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        if title.isEmpty { return nil }
        title = title.prefix(1).uppercased() + title.dropFirst()
        return title
    }

    /// "1. Mix", "2) Bake", "Step 3: Serve", "3️⃣ Serve" → (number, text).
    static func numberedStep(_ raw: String) -> (Int, String)? {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let patterns = [
            #"^(?:step|stap)\s*(\d{1,2})\s*[:.)\-–]?\s*(.+)$"#,
            #"^(\d{1,2})\s*[.)]\s+(.+)$"#,
            #"^(\d{1,2})\s*[-–:]\s+(.+)$"#
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let ns = line as NSString
            if let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
               let number = Int(ns.substring(with: match.range(at: 1))) {
                let text = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty { return (number, text) }
            }
        }
        // Keycap emoji: "1️⃣ Mix".
        if let first = line.unicodeScalars.first, first.properties.numericType != nil,
           line.unicodeScalars.contains(where: { $0.value == 0x20E3 }) {
            let digits = String(line.unicodeScalars.prefix(while: { $0.properties.numericType != nil }).map(Character.init))
            let rest = String(line.unicodeScalars.drop(while: { $0.properties.numericType != nil || $0.value == 0xFE0F || $0.value == 0x20E3 }).map(Character.init))
            let text = rest.trimmingCharacters(in: .whitespaces)
            if let number = Int(digits), !text.isEmpty { return (number, text) }
        }
        return nil
    }

    static func isNoise(_ line: String) -> Bool {
        let lower = line.lowercased()
        if lower.hasPrefix("#") || lower.hasPrefix("@") { return true }
        // A line of only hashtags/mentions.
        let words = lower.split(separator: " ")
        if !words.isEmpty, words.allSatisfy({ $0.hasPrefix("#") || $0.hasPrefix("@") }) { return true }
        if lower.hasPrefix("http") || lower.contains("www.") { return true }
        if noise.contains(where: { lower.hasPrefix($0) || lower.contains(" " + $0 + " for") }) { return true }
        // Calls to action anywhere in a short line ("…and follow for more!").
        let calls = ["follow for more", "follow me", "save this", "save it for later", "for more recipes", "for more easy"]
        return calls.contains { lower.contains($0) }
    }

    /// Removes hashtags at the end of a line and links.
    static func stripInlineNoise(_ line: String) -> String {
        var s = HTMLText.replace(line, #"https?://\S+"#, "")
        s = HTMLText.replace(s, #"(\s#[\p{L}\p{N}_]+)+\s*$"#, "")
        return s
    }

    static func startsLowercase(_ line: String) -> Bool {
        guard let first = line.first else { return false }
        return first.isLowercase
    }

    static let instructionVerbs = ["add", "mix", "stir", "bake", "cook", "heat", "preheat", "combine", "whisk", "pour", "place",
                                   "season", "serve", "fry", "boil", "chop", "slice", "cut", "melt", "blend", "toss", "roast",
                                   "simmer", "let", "remove", "transfer", "top", "spread", "fold", "beat", "voeg", "meng", "bak",
                                   "roer", "verwarm", "snijd", "kook", "doe", "giet", "serveer"]

    static func isInstruction(_ line: String) -> Bool {
        let first = line.lowercased().split(separator: " ").first.map(String.init) ?? ""
        return instructionVerbs.contains(first.trimmingCharacters(in: .punctuationCharacters))
    }

    /// Splits a paragraph at sentence ends.
    static func sentences(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let chars = Array(text)
        for (i, c) in chars.enumerated() {
            current.append(c)
            let atEnd = c == "." || c == "!" || c == "?"
            let nextIsSpace = i + 1 < chars.count && chars[i + 1] == " "
            let prevIsDigit = i > 0 && chars[i - 1].isNumber && i + 1 < chars.count && chars[i + 1].isNumber
            if atEnd, nextIsSpace, !prevIsDigit {
                let s = current.trimmingCharacters(in: .whitespaces)
                if !s.isEmpty { result.append(s) }
                current = ""
            }
        }
        let tail = current.trimmingCharacters(in: .whitespaces)
        if !tail.isEmpty { result.append(tail) }
        return result
    }
}
