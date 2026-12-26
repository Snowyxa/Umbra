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

    /// Small models copy notes in brackets from their instructions into the start of an answer.
    /// Also while it's still being written, so half a note never shows.
    public static func withoutLeadingNote(_ text: String) -> String {
        text.replacingOccurrences(of: #"^\s*\[[^\]]*\]?\s*"#, with: "", options: .regularExpression)
    }

    /// "The": an answer that broke off after a word or two.
    public static func isStub(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = trimmed.last else { return true }
        return trimmed.split(separator: " ").count < 3 && (last.isLetter || last == ",")
    }

    /// For what the model reads. Text from elsewhere (a web page, a name) can hold the signs the model uses to mark
    /// who is talking or which tool to use. With a space in them they are ordinary text.
    public static func withoutMarkers(_ text: String) -> String {
        text.replacingOccurrences(of: #"<(?=[|/a-zA-Z])"#, with: "< ", options: .regularExpression)
    }

    /// Long enough that the text field gets the full width, with its buttons underneath.
    public static func isLong(_ draft: String) -> Bool { draft.count > 60 || draft.contains("\n") }
}
