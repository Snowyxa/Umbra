import Foundation

/// What Umbra knows about you: goals, training, schedule, body, sleep habits and how you like
/// feedback. Kept only on the phone; you can see, edit and delete every line, or switch it off.
public struct UserMemory: Codable, Equatable, Sendable {
    public enum Category: String, Codable, CaseIterable, Sendable {
        case goals, training, schedule, body, sleep, coaching, life

        public var title: String {
            switch self {
            case .goals: return "Goals"
            case .training: return "Training"
            case .schedule: return "Schedule"
            case .body: return "Body & limits"
            case .sleep: return "Sleep"
            case .coaching: return "How you like feedback"
            case .life: return "Life"
            }
        }

        public var symbol: String {
            switch self {
            case .goals: return "target"
            case .training: return "figure.run"
            case .schedule: return "calendar"
            case .body: return "bandage"
            case .sleep: return "moon"
            case .coaching: return "text.bubble"
            case .life: return "person"
            }
        }
    }

    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID
        public var category: Category
        public var text: String
        public var added: Date

        public init(id: UUID = UUID(), category: Category, text: String, added: Date = Date()) {
            self.id = id
            self.category = category
            self.text = text
            self.added = added
        }
    }

    public var entries: [Entry] = []

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    /// Adds a line unless the same thing is already there. Returns true when it was new.
    @discardableResult
    public mutating func add(_ text: String, category: Category, date: Date = Date()) -> Bool {
        let cleaned = Self.tidy(text)
        guard cleaned.count >= 4 else { return false }
        let key = cleaned.lowercased()
        guard !entries.contains(where: { $0.text.lowercased() == key }) else { return false }
        entries.append(Entry(category: category, text: cleaned, added: date))
        // A small, focused memory: the oldest lines go first past 60.
        if entries.count > 60 { entries.removeFirst(entries.count - 60) }
        return true
    }

    public mutating func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func update(_ id: UUID, text: String) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[index].text = Self.tidy(text)
    }

    public func entries(in category: Category) -> [Entry] {
        entries.filter { $0.category == category }
    }

    public var mentionsInjury: Bool {
        entries(in: .body).contains { entry in
            ["injur", "pain", "sore", "hurt", "sprain", "strain", "blessure", "pijn"].contains { entry.text.lowercased().contains($0) }
        }
    }

    /// A few short lines for the AI's instructions, grouped by category.
    public var summary: String {
        Category.allCases.compactMap { category in
            let lines = entries(in: category).suffix(6).map(\.text)
            return lines.isEmpty ? nil : "\(category.title): " + lines.joined(separator: "; ")
        }.joined(separator: "\n")
    }

    static func tidy(_ text: String) -> String {
        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        cleaned = cleaned.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard let first = cleaned.first else { return "" }
        return String(first).uppercased() + cleaned.dropFirst()
    }
}

/// Picks up things worth remembering from what you tell the Companion.
/// Only clear first-person statements count, so questions and chat aren't saved by accident.
public enum MemoryReader {
    public struct Fact: Equatable, Sendable {
        public var category: UserMemory.Category
        public var text: String
    }

    public static func facts(in message: String) -> [Fact] {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
        guard !lower.hasSuffix("?") else { return [] }

        // "Remember that I'm training for a 10k" → saved as said.
        if let range = lower.range(of: #"^(?:please\s+)?remember(?:\s+that)?\s+"#, options: .regularExpression) {
            let said = String(text[range.upperBound...])
            return [Fact(category: category(for: said.lowercased()), text: said)]
        }

        var found: [Fact] = []
        for sentence in sentences(text) {
            let s = sentence.lowercased().replacingOccurrences(of: "’", with: "'")
            let isAboutMe = ["i ", "i'm ", "im ", "my ", "i've ", "i'd "].contains { s.hasPrefix($0) }
            guard isAboutMe else { continue }
            // Things that happened once ("I slept badly") aren't lasting facts.
            let passing = ["today", "yesterday", "last night", "tonight", "this morning", "right now", "just "]
            guard !passing.contains(where: s.contains) else { continue }
            let lasting = ["goal", "want to", "training for", "aim", "every", "usually", "always", "on weekends",
                           "on mondays", "on tuesdays", "on wednesdays", "on thursdays", "on fridays", "on saturdays", "on sundays",
                           "a week", "per week", "times a", "injur", "pain", "hurts", "sore", "prefer", "like it when",
                           "keep it", "don't like", "i'm a ", "i am a ", "i work", "i study", "student", "i play", "i go to the gym",
                           "i lift", "i run", "bedtime", "go to bed", "wake up at", "allergic", "vegetarian", "vegan"]
            guard lasting.contains(where: s.contains) else { continue }
            found.append(Fact(category: category(for: s), text: sentence))
        }
        return found
    }

    static func category(for s: String) -> UserMemory.Category {
        if ["goal", "want to", "training for", "aim to", "trying to"].contains(where: s.contains) { return .goals }
        if ["injur", "pain", "hurt", "sore", "knee", "back", "shoulder", "ankle", "allergic", "asthma"].contains(where: s.contains) { return .body }
        if ["prefer", "keep it", "like it when", "don't like", "be honest", "short answers", "more detail"].contains(where: s.contains) { return .coaching }
        if ["bed", "sleep", "wake up", "nap"].contains(where: s.contains) { return .sleep }
        if ["every", "on weekends", "on mondays", "on tuesdays", "on wednesdays", "on thursdays", "on fridays",
            "on saturdays", "on sundays", "a week", "per week", "times a"].contains(where: s.contains) { return .schedule }
        if ActivitySummary.Kind.find(in: s) != nil || ["train", "gym", "lift", "play"].contains(where: s.contains) { return .training }
        return .life
    }

    static func sentences(_ text: String) -> [String] {
        text.split(whereSeparator: { ".!\n;".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.split(separator: " ").count >= 3 }
    }
}
