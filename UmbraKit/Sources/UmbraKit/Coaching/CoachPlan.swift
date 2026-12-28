import Foundation

/// What a message to the Coach is about. The model only gets the tools and rules for those subjects:
/// everything at once costs so much memory that iOS closes the app.
public enum CoachTopic: String, CaseIterable, Sendable {
    case log, sleep, training, body, app

    /// Words that start with one of these belong to the subject.
    private var stems: [String] {
        switch self {
        case .log: return ["log", "add", "delet", "remov", "undo", "chang", "edit", "fix", "track", "record", "did", "play", "train", "ran",
                           "run", "went", "slept", "nap", "swam", "cycl", "bik", "walk", "lift", "weightlift", "ended", "workout", "session", "activit", "combin", "merg", "join", "split",
                           "tennis", "padel", "volleyball", "squash", "badminton", "box", "climb", "hik", "yoga", "football", "basketball", "hockey", "golf", "row", "dance", "lesson", "match"]
        case .sleep: return ["alarm", "wake", "sleep", "slept", "bed", "nap", "tired", "goal", "buzz", "vibrat"]
        case .training: return ["train", "gym", "week", "plan", "exercis", "stretch", "jump", "serve", "speed", "strong", "strength", "workout",
                                "vo2", "cardio", "rest", "volleyball", "tennis", "schedul", "monday", "tuesday", "wednesday", "thursday",
                                "friday", "saturday", "sunday", "tomorrow"]
        case .body: return ["hurt", "pain", "ache", "aching", "sore", "injur", "weigh", "weight", "height", "tall", "kg", "cm", "knee",
                            "wrist", "elbow", "shoulder", "neck", "back", "hip", "groin", "hamstring", "calf", "ankle", "stiff", "tight"]
        case .app: return ["turn", "switch", "enabl", "disabl", "hide", "theme", "colo", "dark", "light", "pink", "sakura", "matcha", "eclipse", "pearl", "open", "setting", "notif",
                           "remind", "kitchen", "shop", "grocer", "buy", "list", "broadcast", "undo", "app"]
        }
    }

    private func hits(in words: [String]) -> Int {
        words.filter { word in stems.contains { word.hasPrefix($0) } }.count
    }

    /// The most subjects one answer gets.
    public static let most = 3

    /// The subjects of a message, best match first. The previous message counts too, so "left, 5" still belongs
    /// to "my knee hurts". `isLogging` is true while a workout or sleep is being logged step by step.
    public static func find(in message: String, previous: String = "", isLogging: Bool = false) -> [CoachTopic] {
        func ranked(_ text: String) -> [CoachTopic] {
            let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            let scored = allCases.enumerated().map { (order: $0.offset, topic: $0.element, hits: $0.element.hits(in: words)) }
            return scored.filter { $0.hits > 0 }
                .sorted { $0.hits == $1.hits ? $0.order < $1.order : $0.hits > $1.hits }
                .map(\.topic)
        }
        var found: [CoachTopic] = isLogging ? [.log] : []
        // "Undo that" needs the app's tools, whatever else the message is about.
        let undoes = message.plainApostrophes.hasMatch(#"\b(undo|revert|reverse|put (it|that) back|take (it|that) back|take back|(change|put|turn) (it|that) back|how it was|last change|last thing|you (just )?(did|changed)|changed my mind)\b"#)
        if undoes { found.removeAll(); found.append(.app) }
        for topic in ranked(message) + ranked(previous) where !found.contains(topic) { found.append(topic) }
        // Nothing recognised (another language, or small talk): the most used ones, so it can still do things.
        if found.isEmpty { found = [.log, .sleep, .training] }
        return Array(found.prefix(most))
    }

    /// What this subject's tools cost, in tokens (counted with Qwen's own word list, rounded up;
    /// log, sleep and app worked out from the length of their text at the same rate).
    public var toolTokens: Int {
        switch self {
        case .log: return 620
        case .sleep: return 350
        case .training: return 220
        case .body: return 390
        case .app: return 460
        }
    }
    /// The tools that are always there (remember, look up) and the text around all tools.
    public static let baseToolTokens = 340
}

/// How much the Coach's model may read at once, from the memory iOS leaves. Going over it isn't an error
/// the app can catch: iOS closes the app on the spot. So this is checked before every answer.
public struct CoachBudget: Equatable, Sendable {
    /// The most the model reads and writes for one answer, in tokens (about 3/4 of a word each).
    public static let most = 5000
    /// Kept free for the calculations themselves and the rest of the app.
    public static let spareBytes = 250_000_000
    /// Room for the answer and for what the tools report back.
    public static let answerTokens = 400
    public static let toolResultTokens = 500

    /// How many tokens fit.
    public let contextTokens: Int

    /// `freeBytes` 0 means unknown (the simulator).
    public init(freeBytes: Int, bytesPerToken: Int) {
        guard freeBytes > 0, bytesPerToken > 0 else { contextTokens = Self.most; return }
        contextTokens = min(Self.most, max(0, (freeBytes - Self.spareBytes) / bytesPerToken))
    }

    /// A careful guess: real text is nearer 4 letters per token.
    public static func tokens(in text: String) -> Int { (text.utf8.count + 2) / 3 }

    /// Everything the model has to read besides earlier messages.
    public static func fixedTokens(instructions: String, question: String, topics: [CoachTopic]) -> Int {
        tokens(in: instructions) + tokens(in: question) + CoachTopic.baseToolTokens + topics.map(\.toolTokens).reduce(0, +)
    }

    /// How many of the latest messages fit next to the fixed text. Nil when even a question without any history doesn't.
    public func messagesThatFit(fixedTokens: Int, history: [String]) -> Int? {
        var left = contextTokens - fixedTokens - Self.answerTokens - Self.toolResultTokens
        guard left >= 0 else { return nil }
        var count = 0
        for text in history.reversed() {
            left -= Self.tokens(in: text) + 8
            guard left >= 0 else { break }
            count += 1
        }
        return count
    }
}
