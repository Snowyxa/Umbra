import Foundation

/// A question or a remark may never change something. Checked in code, so it works with every model:
/// without this, "is my alarm on?" and "I hate waking up early" switched the alarm.
public enum CoachGuard {
    public enum Refusal: Equatable, Sendable {
        case onlyAsked, notSure, notAboutAlarm, noSwitchAsked

        /// What the model hears instead of the tool's answer.
        public var toolText: String {
            switch self {
            case .onlyAsked: return "NOT DONE. The user only asked something, nothing may change. Answer the question from what you know about them."
            case .notSure: return "NOT DONE. The user is not sure yet, so nothing may change. Just react in one sentence."
            case .notAboutAlarm: return "NOT DONE. This is not about the wake-up alarm. For reminders and notifications use changeSetting."
            case .noSwitchAsked: return "NOT DONE. The user did not ask to turn the alarm on or off. Just react in one sentence."
            }
        }
    }

    /// The tools that change something. The others only read or open.
    private static let changing: Set<String> = [
        "rememberFact", "logActivity", "editActivity", "deleteActivity", "combineActivities", "setAlarm", "setAlarmOn",
        "setAlarmStrength", "setSleepGoal", "planDay", "logInjury", "updateBody", "changeSetting", "setTheme",
        "addToShoppingList", "undo"
    ]
    /// These also wait while you're still thinking about it.
    private static let waitsForSure: Set<String> = ["planDay", "logActivity", "setAlarm", "setAlarmOn", "deleteActivity", "undo"]

    private static let question = #"^(so |and |ok(ay)?,? |hey,? |but |umm? )*(is (?!it (ok|okay|possible|fine))|are |am i |did (i|you|it|he|she|we|they)\b|does |which |how (was|is|did|much|many|long|am|are|come)\b|what (is|was|gym|time|day|did|should|are|do|does|kind|happens)\b|what'?s |why (is|am|are|did|was|does|do)\b|when (is|was|did|does|do|should)\b|should i |do i |have i )"#
    /// These can also start a statement ("did my leg day", "was at the gym"), so they need a question mark.
    private static let questionIfMarked = #"^(so |and |ok(ay)?,? |hey,? |but |umm? )*(did (my|the)|was|were)\b.*\?"#
    private static let maybe = #"\b(might|maybe|perhaps|not sure|thinking (of|about)|was thinking|wonder(ing)?)\b"#
    private static let alarmWords = #"\b(alarm|wake|waking|woken|buzz\w*)\b"#
    private static let switchWords = #"\b(on|off|no|stop|cancel|skip|kill|disable|enable|don'?t|dont|need|want|without|sleep in|set|use|activate|deactivate|back|leave|let|silence|mute)\b"#
    private static let alarmQuestion = #"^(so |and |hey,? |umm? )*(is (my|the) (wake.?up )?alarm (still )?(on|off|set|active)\b|(what time|when) (is|does) (my|the) (wake.?up )?alarm\b|what('s| is) my alarm\b|do i have an? alarm\b)(?!.*\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b)"#

    public static func changes(_ tool: String) -> Bool { changing.contains(tool) }

    /// Why `tool` may not run after `message`, or nil when it may.
    public static func refusal(_ tool: String, message: String) -> Refusal? {
        guard changes(tool) else { return nil }
        let text = message.plainApostrophes
        // A question followed by another sentence can still hold an order.
        if text.hasMatch(question) || text.hasMatch(questionIfMarked), !text.hasMatch(#"[.!?]\s+\w"#) { return .onlyAsked }
        if waitsForSure.contains(tool), !text.contains("?"), text.hasMatch(maybe) { return .notSure }
        if tool == "setAlarmOn" {
            if !text.hasMatch(alarmWords) { return .notAboutAlarm }
            if !text.hasMatch(switchWords) { return .noSwitchAsked }
        }
        return nil
    }

    /// A short answer to the Coach's own question ("left, 5"): it belongs to that question, so it isn't judged alone.
    public static func answersCoach(_ message: String, coachSaid: String?) -> Bool {
        guard let coachSaid, coachSaid.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("?") else { return false }
        return message.split(whereSeparator: \.isWhitespace).count < 5 && !message.contains("?")
    }

    /// What to say instead of the model's answer when it wanted to change something it may not: it often
    /// claims it did. Nil keeps the model's answer (something else did change, or it was a plain question).
    public static func reply(refused: Refusal?, changed: Bool) -> String? {
        guard !changed, let refused else { return nil }
        switch refused {
        case .onlyAsked: return nil
        case .notSure: return "Nothing changed. Tell me when you're sure and I'll do it."
        case .notAboutAlarm, .noSwitchAsked: return "I haven't changed anything. Tell me if you want me to."
        }
    }

    /// "Is my alarm on?": the app knows that itself, no model needed.
    public static func asksAboutAlarm(_ message: String) -> Bool { message.plainApostrophes.hasMatch(alarmQuestion) }

    public static func alarmAnswer(time: String, isOn: Bool) -> String {
        isOn ? "Your alarm is on, for \(time)." : "Your alarm is off."
    }
}

extension String {
    /// Phones type ’ where the patterns expect '.
    var plainApostrophes: String {
        replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func hasMatch(_ pattern: String) -> Bool {
        range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
