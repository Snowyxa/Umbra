import Foundation

/// MiniCPM writes what it wants to do in its answer: `<function name="setAlarm"><param name="hour">7</param></function>`.
/// The AI engine doesn't know this way of writing, so Umbra reads it.
public enum CoachToolText {
    public struct Call: Equatable, Sendable {
        public let name: String
        public let values: [String: String]
    }

    /// Only finished ones: half an order is never carried out.
    public static func calls(in text: String) -> [Call] {
        groups(#"(?s)<function\s+name="([^"]+)"\s*>(.*?)</function>"#, in: text).map { function in
            let values = groups(#"(?s)<param\s+name="([^"]+)"\s*>(.*?)</param>"#, in: function[1])
                .map { ($0[0], plain($0[1])) }
            return Call(name: function[0], values: Dictionary(values) { first, _ in first })
        }
    }

    /// What you may see of it, also while it's still being written.
    public static func visible(_ text: String) -> String {
        text.replacingOccurrences(of: #"(?s)<function\b.*?(?:</function>|$)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func plain(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("<![CDATA["), trimmed.hasSuffix("]]>") else { return trimmed }
        return String(trimmed.dropFirst(9).dropLast(3))
    }

    private static func groups(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { index in Range(match.range(at: index), in: text).map { String(text[$0]) } ?? "" }
        }
    }
}
