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
        let escaped = NSRegularExpression.escapedPattern(for: key)
        let patterns = [
            #"<meta[^>]+(?:property|name|itemprop)\s*=\s*["']"# + escaped + #"["'][^>]*?content\s*=\s*"([^"]*)""#,
            #"<meta[^>]+(?:property|name|itemprop)\s*=\s*["']"# + escaped + #"["'][^>]*?content\s*=\s*'([^']*)'"#,
            #"<meta[^>]+content\s*=\s*"([^"]*)"[^>]*?(?:property|name|itemprop)\s*=\s*["']"# + escaped + #"["']"#
        ]
        for pattern in patterns {
            if let value = firstMatch(pattern, in: html, group: 1) {
                let decoded = decodeEntities(value).trimmingCharacters(in: .whitespacesAndNewlines)
                if !decoded.isEmpty { return decoded }
            }
        }
        return nil
    }

    /// The first capture group of a regex match.
    static func firstMatch(_ pattern: String, in text: String, group: Int = 1, options: NSRegularExpression.Options = [.caseInsensitive]) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > group else { return nil }
        let range = match.range(at: group)
        guard range.location != NSNotFound else { return nil }
        return ns.substring(with: range)
    }

    /// Every match's capture group.
    static func allMatches(_ pattern: String, in text: String, group: Int = 1) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            let range = match.range(at: group)
            return range.location == NSNotFound ? nil : ns.substring(with: range)
        }
    }

    static func replace(_ text: String, _ pattern: String, _ template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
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
