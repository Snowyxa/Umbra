import Foundation

/// General knowledge ("what does creatine do?") has nothing to do with your data or the app. The model without
/// Umbra's extra training answers those, with a short instruction and no tools: the trained one gets facts wrong more often.
public enum CoachFacts {
    public static let prompt = """
    You are a careful sports coach. Answer the question with facts that are well known and certain.
    - Use 1 to 3 short, plain sentences. No lists, no bold, no greeting. Answer only what they asked, then stop.
    - Mention a doctor only when the question is about medicine, illness, pain or an injury. Then say when to see one.
    - If you are not sure of something, leave it out.
    """
    /// Asked first, when the answer may be on Wikipedia.
    public static let titlePrompt = "Give the title of the English Wikipedia page that best answers the question. Only the title, nothing else. "
        + "Examples: \"What does creatine do?\" -> Creatine. \"How many calories are in a gram of fat?\" -> Food energy. \"Why do muscles cramp?\" -> Cramp."
    public static let pageRule = "\n- Below is a text from Wikipedia. If it answers the question, use its facts. If it is about something else, ignore it and don't mention it."

    public static func isGeneral(_ message: String, followsUp: Bool) -> Bool {
        let text = message.plainApostrophes
        guard !text.hasMatch(plan), !followsUp, text.count <= 140, !text.contains("\n"), text.hasMatch(question) else { return false }
        // "Tell me" and "does it take" are only ways of asking: the "me" and "it" in them aren't about you.
        let rest = text.without(#"\btell me\b|\bcan you explain\b"#).without(#"\b(it is|is it|does it|it takes?|take it|it take)\b"#)
        if text.hasMatch(bodyHowTo), !rest.hasMatch(app) { return true }
        return !(rest.hasMatch(mine) || rest.hasMatch(app) || rest.hasMatch(getBetter))
    }

    /// It only makes sense after what was said before ("and why is that?", "how much?").
    public static func followsUp(_ message: String, coachSaid: String?) -> Bool {
        guard let coachSaid else { return false }
        return CoachGuard.answersCoach(message, coachSaid: coachSaid)
            || message.split(whereSeparator: \.isWhitespace).count <= 2
            || message.hasMatch(#"^and\b"#)
    }

    /// Only "what is…" and "explain…" are looked up: looking up everything made answers worse.
    public static func wantsPage(_ question: String) -> Bool {
        question.plainApostrophes.hasMatch(#"^(so |and |ok(ay)?,? |hey,? )*(what('s| is| are| does)|explain)\b(?!.*\b(difference|good|best|normal|muscles|do i|should)\b)"#)
    }

    /// The page is only used when its title is what was asked about. `page` is "Title (Wikipedia): text".
    public static func matches(_ question: String, page: String) -> Bool {
        let title = (page.components(separatedBy: " (Wikipedia)").first ?? "").lowercased()
            .replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: "β", with: "beta")
        let words = title.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.filter { $0.count >= 3 }.map { $0.prefix(5) }
        let asked = question.lowercased()
        let hits = words.filter { asked.contains($0) }.count
        return !words.isEmpty && hits >= max(1, (words.count + 1) / 2)
    }

    /// The model says the page didn't help: then it answers again without it.
    public static func saysNotCovered(_ answer: String) -> Bool {
        answer.hasMatch(#"(text|article|wikipedia|passage)\b.{0,60}\b(not|n't|only)\b|don't have (specific )?information|not mentioned"#)
    }

    private static let question = #"^(so |and |ok(ay)?,? |hey,? |but )*(what|why|how|when|which|is|are|do|does|can|could|should|will|explain|tell me (about|what|why|how))\b"#
    private static let mine = #"\b(my|mine|i'm|im|i've|i'll|i did|i do\b(?! i)|do i have|do i need to be|should i (be|go|get up)|did i|was i|am i|have i|had i|me|you|your|we|today|tonight|yesterday|tomorrow|now|this (morning|evening|week|month|afternoon)|last (night|week|month|time)|lately|recently|so far|usually|normally|ever)\b"#
    private static let app = #"\b(app|alarm|kitchen|strain|theme|widget|broadcast|band|setting|settings|profile|shopping|list|recipe|recipes|feature|battery|notification|notifications|buzz|remind|reminder|logged|log|add|delete|remove|undo|rename|set|turn|change|switch|sleep goal|bedtime|exercise|exercises|stretch|stretches|drill|drills|workout|workouts|that|it|this|umbra|recovery score|dark mode)\b"#
    /// "How do I warm up?" is about everyone, despite the "I".
    private static let bodyHowTo = #"\bhow (do|can|should) i (warm|treat|stop|prevent|avoid|cool|know|breathe|lower|calm)\b"#
    private static let getBetter = #"\b(jump(ing)? higher|faster|quicker|stronger|get better|improve|more (speed|power))\b"#
    private static let plan = #"\b(i (play|move|swap|put|skip|have|see|train|go|eat|run|take)\b(?! (\w+ )?(ibuprofen|\w*pills|supplements)).*\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday|next|most|day)|train next|(leg|chest|back|arm|rest|push|pull|upper|lower) day|(on|to|for|last|next) (monday|tuesday|wednesday|thursday|friday|saturday|sunday)|next)\b"#
}

private extension String {
    func without(_ pattern: String) -> String {
        replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive])
    }
}
