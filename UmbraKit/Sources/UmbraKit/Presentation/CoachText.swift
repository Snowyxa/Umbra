import Foundation

/// The model writes with signs for bold words, titles and lists. The chat shows plain text, so they'd be seen as stars.
public enum CoachText {
    public static func plain(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            line.replacingOccurrences(of: #"^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"^(\s*)[-*]\s+"#, with: "$1• ", options: .regularExpression)
                .replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "`", with: "")
                // Half a sign, while the answer is still being written.
                .replacingOccurrences(of: #"(?<=\S)\*$|^\*$"#, with: "", options: .regularExpression)
        }
        .joined(separator: "\n")
    }

    /// Long enough that the text field gets the full width, with its buttons underneath.
    public static func isLong(_ draft: String) -> Bool { draft.count > 60 || draft.contains("\n") }
}
