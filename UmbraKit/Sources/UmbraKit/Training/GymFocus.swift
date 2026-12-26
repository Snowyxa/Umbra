import Foundation

/// What you trained in the gym. Umbra reads it from the sets you log, or you mark it after a session.
public enum GymFocus: String, Codable, CaseIterable, Identifiable, Sendable {
    case upper, lower, fullBody, chest, back, shoulders, rearDelts, arms, biceps, triceps, forearms, core

    /// The big ones, to pick from by hand. The small ones come from your sets and from what you tell the Coach.
    public static let choices: [GymFocus] = [.upper, .lower, .fullBody, .chest, .back, .shoulders, .arms, .core]

    /// The big part a small muscle belongs to.
    public var part: GymFocus {
        switch self {
        case .rearDelts: return .shoulders
        case .biceps, .triceps, .forearms: return .arms
        default: return self
        }
    }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .fullBody: return "Full body"
        case .rearDelts: return "Rear delts"
        default: return rawValue.capitalized
        }
    }

    /// What a guided workout trains, so you don't have to mark it.
    public static func trained(by workoutID: String) -> [GymFocus]? {
        switch workoutID {
        case "lower-power": return [.lower]
        case "upper-shoulders": return [.upper]
        case "full-athletic": return [.fullBody]
        case "calisthenics": return [.lower, .core]
        case "calisthenic-shoulders": return [.shoulders]
        case "calisthenic-chest": return [.chest, .triceps]
        case "calisthenic-back": return [.back, .biceps]
        case "tennis-power": return [.fullBody]
        case "tennis-control": return [.upper, .core]
        default: return nil
        }
    }
}

extension GymFocus {
    private static let words: [String: [GymFocus]] = [
        "chest": [.chest], "pecs": [.chest], "borst": [.chest], "back": [.back], "lats": [.back], "rug": [.back],
        "shoulder": [.shoulders], "shoulders": [.shoulders], "delts": [.shoulders], "schouders": [.shoulders],
        "arm": [.arms], "arms": [.arms], "armen": [.arms], "bicep": [.biceps], "biceps": [.biceps], "tricep": [.triceps], "triceps": [.triceps],
        "forearm": [.forearms], "forearms": [.forearms], "onderarmen": [.forearms],
        "leg": [.lower], "legs": [.lower], "quads": [.lower], "hamstrings": [.lower], "glutes": [.lower], "calves": [.lower], "benen": [.lower],
        "abs": [.core], "core": [.core], "obliques": [.core], "buikspieren": [.core]
    ]

    /// Names of more than one word. Read first and taken out, so "rear delts" isn't also shoulders.
    private static let phrases: [(pattern: String, parts: [GymFocus])] = [
        (#"\brear\s+(?:delt|deltoid|shoulder)s?\b"#, [.rearDelts]),
        (#"\bupper\s+body\b"#, [.upper]), (#"\blower\s+body\b"#, [.lower]), (#"\b(?:full|whole|total)\s+body\b"#, [.fullBody]),
        (#"\bpush\s+(?:day|workout|session)\b"#, [.chest, .shoulders, .triceps]), (#"\bpull\s+(?:day|workout|session)\b"#, [.back, .biceps])
    ]

    /// Not something you trained: "not chest", "my shoulder hurts", "I came back".
    private static let notTrained = [
        #"\b(?:not|no|without|instead of|except|skipped|didn't (?:do|train|hit))\s+(?:(?:my|any|the|a)\s+)?(?:\w+\s+(?:delts?|body)\b|\w+)"#,
        #"\b(?:to|in)\s+my\s+(?:(?:lower|upper|left|right)\s+)?\w+"#,
        #"(?:\b(?:lower|upper|left|right)\s+)?\b\w+\s+(?:hurts?|aches?|pain|injury|(?:is|are|was|were|feels?)\s+(?:\w+\s+)?(?:sore|stiff|tight|painful|tired))\b"#,
        #"\b(?:came|come|coming|got|get|went|go|going|i'm|am)\s+back\b"#, #"\bback\s+(?:home|then|again|to)\b"#
    ]

    /// The muscles you say you trained: "a shoulder workout with rear delts". Nothing is guessed.
    public static func find(in text: String) -> [GymFocus] {
        var lower = ActivityDialog.normalize(text)
        for pattern in notTrained { lower = lower.replacingOccurrences(of: pattern, with: " ", options: .regularExpression) }
        var found: Set<GymFocus> = []
        for phrase in phrases where lower.range(of: phrase.pattern, options: .regularExpression) != nil {
            found.formUnion(phrase.parts)
            lower = lower.replacingOccurrences(of: phrase.pattern, with: " ", options: .regularExpression)
        }
        for word in ActivityDialog.words(lower) { found.formUnion(words[word] ?? []) }
        return allCases.filter(found.contains)
    }

    /// "Shoulders, rear delts"
    public static func list(_ parts: [GymFocus]) -> String {
        let text = parts.map { $0.title.lowercased() }.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

extension Set where Element == GymFocus {
    /// "Arms" is on when you trained biceps.
    public func has(_ choice: GymFocus) -> Bool { contains { $0.part == choice } }

    /// Turning "Arms" off also takes out biceps.
    public mutating func togglePart(_ choice: GymFocus) {
        if has(choice) { self = filter { $0.part != choice } } else { insert(choice) }
    }
}

extension Set {
    /// In when it was out, out when it was in.
    public mutating func toggle(_ member: Element) {
        if remove(member) == nil { insert(member) }
    }
}
