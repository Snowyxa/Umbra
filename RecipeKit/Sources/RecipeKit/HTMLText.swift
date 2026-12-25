import Foundation

/// Small helpers for reading text out of HTML pages without a full parser.
public enum HTMLText {
    static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "#39": "'", "nbsp": " ",
        "ndash": "–", "mdash": "—", "hellip": "…", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“",
        "deg": "°", "frac12": "½", "frac14": "¼", "frac34": "¾", "eacute": "é", "egrave": "è", "euml": "ë",
        "iuml": "ï", "ouml": "ö", "uuml": "ü", "auml": "ä", "copy": "©", "middot": "·", "bull": "•", "times": "×"
    ]

    /// Turns "&amp;", "&#39;", "&#x1F525;" into the characters they stand for.
    public static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var index = text.startIndex
        while index < text.endIndex {
            let c = text[index]
            if c == "&", let semi = text[index...].prefix(12).firstIndex(of: ";") {
                let name = String(text[text.index(after: index)..<semi])
                if let decoded = decode(name) {
                    out += decoded
                    index = text.index(after: semi)
                    continue
                }
            }
            out.append(c)
            index = text.index(after: index)
        }
        return out
    }

    static func decode(_ name: String) -> String? {
        if let value = named[name] { return value }
        guard name.hasPrefix("#") else { return nil }
        let digits = name.dropFirst()
        let number: UInt32?
        if digits.first == "x" || digits.first == "X" {
            number = UInt32(digits.dropFirst(), radix: 16)
        } else {
            number = UInt32(digits)
        }
        guard let n = number, let scalar = Unicode.Scalar(n) else { return nil }
        return String(Character(scalar))
    }

    /// Plain text from an HTML fragment: `<br>` and block ends become new lines, tags go, entities are decoded.
    public static func plainText(_ html: String) -> String {
        var s = html
        s = replace(s, #"<br\s*/?>"#, "\n")
        s = replace(s, #"</(p|div|li|h[1-6])>"#, "\n")
        s = replace(s, #"<(script|style)[^>]*>[\s\S]*?</\1>"#, "")
        s = replace(s, #"<[^>]+>"#, "")
        s = decodeEntities(s)
        // Tidy spaces on each line and drop runs of blank lines.
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        var result: [String] = []
        for line in lines {
            if line.isEmpty, result.last?.isEmpty ?? true { continue }
            result.append(line)
        }
        while result.last?.isEmpty == true { result.removeLast() }
        return result.joined(separator: "\n")
    }

    /// The content of a `<meta property="og:..." content="...">` tag, in either attribute order.
    public static func meta(_ key: String, in html: String) -> String? {
        // Two passes that each walk the text once: first whole tags (a ">" inside quotes doesn't end one), then their attributes.
        for tag in allMatches(#"(<meta(?:"(?:(?!<meta)[^"])*"|'(?:(?!<meta)[^'])*'|[^<>"']+|<(?!meta))*)"#, in: html)
            .lazy.filter({ $0.range(of: key, options: .caseInsensitive) != nil }).prefix(100) {
            var isAsked = false
            var content: String?
            for attribute in matches(#"(?<![\w:-])([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')"#, in: tag) {
                let value = capture(2, of: attribute, in: tag) ?? capture(3, of: attribute, in: tag) ?? ""
                switch capture(1, of: attribute, in: tag)?.lowercased() ?? "" {
                case "property", "name", "itemprop": if value.lowercased() == key.lowercased() { isAsked = true }
                case "content": if content == nil { content = value }
                default: break
                }
            }
            guard isAsked, let content else { continue }
            let decoded = decodeEntities(content).trimmingCharacters(in: .whitespacesAndNewlines)
            if !decoded.isEmpty { return decoded }
        }
        return nil
    }

    /// A page can be written so that searching it takes hours. After this many seconds, what was found is enough.
    private static let patience = 2.0

    private final class Finds: @unchecked Sendable { var matches: [NSTextCheckingResult] = [] }

    /// Every match, or only the first. All searching in pages goes through here, so it always ends.
    private static func matches(_ pattern: String, in text: String, onlyFirst: Bool = false) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let finds = Finds()
        let deadline = Date().addingTimeInterval(patience)
        let all = NSRange(location: 0, length: (text as NSString).length)
        // `.reportProgress` also calls this in the middle of a long search, without a match.
        regex.enumerateMatches(in: text, options: [.reportProgress], range: all) { match, _, stop in
            if let match { finds.matches.append(match) }
            if (onlyFirst && match != nil) || Date() > deadline { stop.pointee = true }
        }
        return finds.matches
    }

    /// The first match's capture group.
    static func firstMatch(_ pattern: String, in text: String, group: Int = 1) -> String? {
        matches(pattern, in: text, onlyFirst: true).first.flatMap { capture(group, of: $0, in: text) }
    }

    /// Every match's capture group.
    static func allMatches(_ pattern: String, in text: String, group: Int = 1) -> [String] {
        matches(pattern, in: text).compactMap { capture(group, of: $0, in: text) }
    }

    private static func capture(_ group: Int, of match: NSTextCheckingResult, in text: String) -> String? {
        guard match.numberOfRanges > group else { return nil }
        let range = match.range(at: group)
        return range.location == NSNotFound ? nil : (text as NSString).substring(with: range)
    }

    /// Every match replaced by exactly this text.
    static func replace(_ text: String, _ pattern: String, _ replacement: String) -> String {
        let found = matches(pattern, in: text)
        guard !found.isEmpty else { return text }
        let ns = text as NSString
        var out = ""
        var end = 0
        for match in found {
            out += ns.substring(with: NSRange(location: end, length: match.range.location - end)) + replacement
            end = match.range.location + match.range.length
        }
        return out + ns.substring(from: end)
    }

    /// Reads a JSON string literal that starts right after `"key":"` in a page, undoing its escapes.
    static func jsonString(after key: String, in text: String) -> String? {
        guard let start = text.range(of: "\"\(key)\":\"") else { return nil }
        var raw = "\""
        var index = start.upperBound
        var escaping = false
        while index < text.endIndex {
            let c = text[index]
            raw.append(c)
            if escaping {
                escaping = false
            } else if c == "\\" {
                escaping = true
            } else if c == "\"" {
                break
            }
            index = text.index(after: index)
        }
        guard raw.count >= 2, raw.last == "\"",
              let data = "[\(raw)]".data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [String] else { return nil }
        return array.first
    }
}
