import Foundation

/// The steps of a recipe as one piece of text, so you can select from any step to any other.
public enum StepText {
    /// A line break inside a step. It keeps the step one paragraph, so its lines stay lined up.
    static let softBreak = "\u{2028}"

    /// One step, ready to go behind its number and a tab.
    public static func onePiece(_ step: String) -> String {
        step.replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r\n", with: softBreak)
            .replacingOccurrences(of: "\n", with: softBreak)
    }

    /// What lands on the clipboard: "1. Heat the oil." on its own line, also when you selected only a part.
    public static func forCopying(_ selected: String) -> String {
        selected.components(separatedBy: "\n").map { line in
            guard let tab = line.firstIndex(of: "\t") else { return line }
            let number = line[..<tab], step = line[line.index(after: tab)...]
            return number.isEmpty ? String(step) : "\(number). \(step)"
        }
        .joined(separator: "\n")
        .replacingOccurrences(of: softBreak, with: "\n")
    }
}
