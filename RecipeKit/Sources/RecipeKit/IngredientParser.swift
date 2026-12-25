import Foundation

/// Reads one ingredient line like "1 1/2 cups flour, sifted" into amount, unit, name and note.
public enum IngredientParser {
    /// Unicode fractions people type or paste.
    static let unicodeFractions: [Character: String] = [
        "½": "1/2", "⅓": "1/3", "⅔": "2/3", "¼": "1/4", "¾": "3/4",
        "⅕": "1/5", "⅖": "2/5", "⅗": "3/5", "⅘": "4/5", "⅙": "1/6", "⅚": "5/6",
        "⅛": "1/8", "⅜": "3/8", "⅝": "5/8", "⅞": "7/8"
    ]

    /// Small number words at the start of a line.
    static let numberWords: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "half": 0.5, "een": 1, "twee": 2, "drie": 3, "vier": 4, "vijf": 5, "zes": 6, "halve": 0.5
    ]

    /// Phrases that mean "no fixed amount".
    static let looseAmounts = ["to taste", "as needed", "for garnish", "to serve", "optional", "naar smaak"]

    /// Parses a line. Returns nil for empty lines or lines with nothing but symbols.
    public static func parse(_ rawLine: String) -> Ingredient? {
        let line = clean(rawLine)
        guard !line.isEmpty, line.rangeOfCharacter(from: .letters) != nil else { return nil }
        var rest = Substring(normalizeFractions(line))
        var quantity: Double?
        var high: Double?

        // 1. The amount, maybe a range.
        if case let (value, after)? = readNumber(rest) {
            quantity = value
            rest = after
            if case let (value2, after2)? = readRangeEnd(rest) {
                high = value2
                rest = after2
            }
        } else if case let (value, after)? = readNumberWord(rest) {
            quantity = value
            rest = after
        }

        // 2. A size in brackets right after the amount, e.g. "1 (400g) can".
        var notes: [String] = []
        rest = rest.drop(while: { $0 == " " })
        if quantity != nil, rest.first == "(", let close = rest.firstIndex(of: ")") {
            notes.append(String(rest[rest.index(after: rest.startIndex)..<close]).trimmingCharacters(in: .whitespaces))
            rest = rest[rest.index(after: close)...]
        }

        // 3. The unit, glued ("200g") or as a word ("2 cups").
        var unit: IngredientUnit?
        if quantity != nil, case let (found, after)? = readUnit(rest) {
            unit = found
            rest = after
        }

        // 4. "of" / "van" after a unit: "2 cups of flour".
        var text = rest.trimmingCharacters(in: .whitespaces)
        for filler in ["of ", "van ", "x "] where text.lowercased().hasPrefix(filler) {
            text = String(text.dropFirst(filler.count))
        }

        // 5. Name and note: split at the first comma, and pull out "to taste" and friends.
        var name = text
        if let comma = text.firstIndex(of: ",") {
            name = String(text[..<comma])
            notes.append(text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces))
        }
        // A trailing bracket is a note too: "butter (softened)".
        if name.hasSuffix(")"), let open = name.lastIndex(of: "("), open != name.startIndex {
            notes.insert(String(name[name.index(after: open)..<name.index(before: name.endIndex)]), at: 0)
            name = String(name[..<open])
        }
        let lowered = name.lowercased()
        for phrase in looseAmounts where lowered.hasSuffix(" " + phrase) {
            name = String(name.dropLast(phrase.count + 1))
            notes.append(phrase)
            break
        }
        name = name.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-–:.")))
        if name.isEmpty, let u = unit {
            // "2 cloves" alone: the unit is the thing.
            name = u.label(plural: (quantity ?? 1) > 1)
            unit = nil
        }
        guard !name.isEmpty else { return nil }
        let note = notes.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: ", ")
        return Ingredient(quantity: quantity, quantityHigh: high, unit: unit, name: name,
                          note: note.isEmpty ? nil : note, original: line)
    }

    /// True when a line reads like an ingredient: it starts with an amount, or is short and has no sentence verbs.
    public static func looksLikeIngredient(_ rawLine: String, requireAmount: Bool = false) -> Bool {
        let line = clean(rawLine)
        guard !line.isEmpty, line.count <= 90, let parsed = parse(line) else { return false }
        if parsed.quantity != nil {
            // "1 hour in the oven" isn't an ingredient.
            let first = parsed.name.lowercased().split(separator: " ").first.map(String.init) ?? ""
            return !["hour", "hours", "minute", "minutes", "min", "mins", "uur", "minuten"].contains(first)
        }
        if requireAmount { return false }
        let words = line.split(separator: " ")
        guard words.count <= 6, !line.hasSuffix("."), !line.hasSuffix("!"), !line.hasSuffix("?") else { return false }
        return true
    }

    // MARK: - Pieces

    /// Strips bullets, dashes, check marks and emoji at the start, and extra spaces.
    public static func clean(_ line: String) -> String {
        var s = Substring(line.trimmingCharacters(in: .whitespacesAndNewlines))
        while let first = s.first, isBulletLike(first) {
            s = s.dropFirst()
            s = s.drop(while: { $0 == " " })
        }
        return s.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: " ")
    }

    static func isBulletLike(_ c: Character) -> Bool {
        if "-–—•·*▪︎▫️◦‣⁃>~+".contains(c) { return true }
        if c.isLetter || c.isNumber || c == "(" || unicodeFractions[c] != nil { return false }
        // Emoji and other symbols ("✔️", "🧄", "🔸").
        return c.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.properties.isEmoji && $0.value > 0x2000 }
            || c.unicodeScalars.allSatisfy { CharacterSet.symbols.contains($0) || CharacterSet.punctuationCharacters.contains($0) }
    }

    /// "1½" → "1 1/2", "½" → "1/2".
    static func normalizeFractions(_ s: String) -> String {
        var out = ""
        for c in s {
            if let frac = unicodeFractions[c] {
                if let last = out.last, last.isNumber { out.append(" ") }
                out.append(frac)
            } else {
                out.append(c)
            }
        }
        return out
    }

    /// Reads "2", "1.5", "1,5", "1/2", "1 1/2" at the start.
    static func readNumber(_ s: Substring) -> (Double, Substring)? {
        var rest = s.drop(while: { $0 == " " })
        guard case let (first, after)? = readSimpleNumber(rest) else { return nil }
        rest = after
        var value = first
        // A whole number followed by a fraction: "1 1/2".
        if first == first.rounded(), !rest.isEmpty, rest.first == " " {
            let trimmed = rest.drop(while: { $0 == " " })
            if case let (frac, after2)? = readFraction(trimmed) {
                value += frac
                rest = after2
            }
        }
        return (value, rest)
    }

    static func readSimpleNumber(_ s: Substring) -> (Double, Substring)? {
        if let fraction = readFraction(s) { return fraction }
        var digits = ""
        var index = s.startIndex
        while index < s.endIndex {
            let c = s[index]
            if c.isASCII && c.isNumber {
                digits.append(c)
            } else if (c == "." || c == ","), !digits.isEmpty, !digits.contains("."),
                      let next = s.index(index, offsetBy: 1, limitedBy: s.endIndex), next < s.endIndex,
                      s[next].isASCII && s[next].isNumber {
                digits.append(".")
            } else {
                break
            }
            index = s.index(after: index)
        }
        // A longer row of digits is a phone number or a joke, not an amount.
        guard !digits.isEmpty, let value = Double(digits), value < 1_000_000_000 else { return nil }
        return (value, s[index...])
    }

    static func readFraction(_ s: Substring) -> (Double, Substring)? {
        let pattern = s.prefix(7)
        guard let slash = pattern.firstIndex(of: "/") else { return nil }
        let top = s[s.startIndex..<slash]
        guard !top.isEmpty, top.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        var index = s.index(after: slash)
        var bottom = ""
        while index < s.endIndex, s[index].isASCII, s[index].isNumber {
            bottom.append(s[index])
            index = s.index(after: index)
        }
        guard let t = Double(top), let b = Double(bottom), b > 0 else { return nil }
        return (t / b, s[index...])
    }

    /// Reads "-3", "–3", " to 3", " tot 3" after a number.
    static func readRangeEnd(_ s: Substring) -> (Double, Substring)? {
        let trimmed = s.drop(while: { $0 == " " })
        for sep in ["-", "–", "—", "to ", "tot ", "or "] where trimmed.hasPrefix(sep) {
            if let result = readNumber(trimmed.dropFirst(sep.count)) { return result }
        }
        return nil
    }

    static func readNumberWord(_ s: Substring) -> (Double, Substring)? {
        let trimmed = s.drop(while: { $0 == " " })
        guard let space = trimmed.firstIndex(of: " ") else { return nil }
        let word = trimmed[..<space].lowercased()
        guard let value = numberWords[word] else { return nil }
        let after = trimmed[space...]
        // "a"/"an" only count before a unit ("a pinch of salt"), so "A little butter" keeps its words.
        if word == "a" || word == "an" || word == "een", readUnit(after) == nil { return nil }
        return (value, after)
    }

    /// Reads a unit at the start, glued to the number or as the next word.
    static func readUnit(_ s: Substring) -> (IngredientUnit, Substring)? {
        let glued = !s.isEmpty && s.first != " "
        let trimmed = s.drop(while: { $0 == " " })
        // "fl oz" is two words.
        let lower = trimmed.lowercased()
        for twoWord in ["fl oz", "fl. oz", "fl.oz"] where lower.hasPrefix(twoWord) {
            let after = trimmed.dropFirst(twoWord.count)
            if after.isEmpty || after.first == " " || after.first == "." { return (.fluidOunce, after.drop(while: { $0 == "." })) }
        }
        var word = ""
        var index = trimmed.startIndex
        while index < trimmed.endIndex, trimmed[index].isLetter {
            word.append(trimmed[index])
            index = trimmed.index(after: index)
        }
        guard !word.isEmpty, let unit = IngredientUnit.words[word.lowercased()] ?? IngredientUnit.words[word] else { return nil }
        var after = trimmed[index...]
        if after.first == "." { after = after.dropFirst() }
        // A unit word must end there: "gr" in "green" must not count.
        if let next = after.first, next.isLetter { return nil }
        // "l" and "c" are only units when glued to the number or followed by a space.
        if ["l", "c", "g"].contains(word.lowercased()), !glued, after.first != " " { return nil }
        return (unit, after)
    }
}
