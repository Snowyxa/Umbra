import Foundation

/// The Companion tab's "brain", for now without AI: it recognises a few plain requests
/// and turns them into an action plus a reply. Later a language model can produce the same
/// `CompanionIntent`s, so the app side (what each action does) stays the same.
public enum CompanionIntent: Equatable, Sendable {
    case setAlarm(hour: Int, minute: Int)
    case alarm(on: Bool)
    case setGoal(SleepGoal)
    /// "I slept from 23:30 to 7:15", "played tennis 18:00-19:30"
    case logActivity(ActivitySummary.Kind, startHour: Int, startMinute: Int, endHour: Int, endMinute: Int)
    /// "delete my last nap", "remove the last activity"
    case deleteActivity(ActivitySummary.Kind?)
    case askRecovery
    case askSleep
    case askStrain
    case askHRV
    case askBedtime
    case editActivity
    case greeting
    case help
    case unknown

    /// A command with everything it needs, which the app can do at once without asking the AI.
    public var isCompleteAction: Bool {
        switch self {
        case .setAlarm, .alarm, .setGoal, .logActivity, .deleteActivity: return true
        default: return false
        }
    }

    /// Reads a typed or spoken sentence.
    public static func parse(_ text: String) -> CompanionIntent {
        let lower = text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lower.isEmpty else { return .unknown }
        func has(_ words: String...) -> Bool { words.contains { lower.contains($0) } }

        // Logging something with a time range comes first: "I slept from 23:30 to 7:15".
        if !has("alarm"), let range = timeRange(in: lower) {
            let kind = ActivitySummary.Kind.find(in: lower) ?? .activity
            return .logActivity(kind, startHour: range.start.hour, startMinute: range.start.minute,
                                endHour: range.end.hour, endMinute: range.end.minute)
        }
        if has("delete", "remove", "undo") && has("activity", "workout", "nap", "sleep", "last", "entry") {
            return .deleteActivity(ActivitySummary.Kind.find(in: lower.replacingOccurrences(of: "activity", with: "")))
        }

        let aboutAlarm = has("alarm", "wake me", "wake up", "wake-up", "wake time")
        if aboutAlarm, let time = time(in: lower) {
            return .setAlarm(hour: time.hour, minute: time.minute)
        }
        if has("alarm") {
            if has(" off", "disable", "turn off", "stop", "cancel", "no alarm") { return .alarm(on: false) }
            if has(" on", "enable", "turn on") { return .alarm(on: true) }
        }
        if has("goal", "tomorrow i want", "i want to") || (has("sleep") && has("peak", "perform", "get by")) {
            if has("peak") { return .setGoal(.peak) }
            if has("perform") { return .setGoal(.perform) }
            if has("get by", "getby") { return .setGoal(.getBy) }
        }
        if has("activity", "workout", "training", "logged") && has("wrong", "earlier", "later", "edit", "change", "fix", "incorrect", "not correct", "start", "end") {
            return .editActivity
        }
        if has("bedtime", "go to bed", "when should i sleep", "when to sleep") { return .askBedtime }
        if has("recovery", "recovered") { return .askRecovery }
        if has("hrv", "variability") { return .askHRV }
        if has("strain", "effort") { return .askStrain }
        if has("sleep", "slept") { return .askSleep }
        if has("help", "what can you", "what do you") { return .help }
        if ["hi", "hey", "hello", "yo", "hallo", "hoi"].contains(where: { lower == $0 || lower.hasPrefix($0 + " ") || lower.hasPrefix($0 + "!") }) {
            return .greeting
        }
        return .unknown
    }

    /// Finds two times joined by "to", "until", "till", "and" or a dash: "from 23:30 to 7:15", "18-19:30", "11pm till 7am".
    public static func timeRange(in text: String) -> (start: (hour: Int, minute: Int), end: (hour: Int, minute: Int))? {
        let clock = #"(\d{1,2}(?:\s*[:.h]\s*\d{2})?\s*(?:am|pm|a\.m\.|p\.m\.)?)"#
        let pattern = clock + #"\s*(?:to|until|till|til|and|-|–|—)\s*"# + clock
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let first = Range(match.range(at: 1), in: text), let second = Range(match.range(at: 2), in: text) else { return nil }
        var start = clockTime(String(text[first]))
        let endText = String(text[second])
        guard let end = clockTime(endText), start != nil else { return nil }
        // "11 to 7am": the start borrows nothing, but "10-11pm" means 10pm.
        if let s = start, !text[first].contains("m"), endText.hasSuffix("pm") || endText.hasSuffix("p.m."), s.hour < 12, end.hour >= 12, s.hour + 12 <= end.hour {
            start = (s.hour + 12, s.minute)
        }
        return (start!, end)
    }

    /// One clock time on its own: "7", "7:15", "23.30", "7am", "6:15 pm".
    public static func clockTime(_ text: String) -> (hour: Int, minute: Int)? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let regex = try? NSRegularExpression(pattern: #"^(\d{1,2})(?:\s*[:.h]\s*(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)?$"#),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) else { return nil }
        func group(_ i: Int) -> String? {
            guard let range = Range(match.range(at: i), in: trimmed) else { return nil }
            return String(trimmed[range])
        }
        guard var hour = Int(group(1) ?? "") else { return nil }
        let minute = Int(group(2) ?? "0") ?? 0
        if let suffix = group(3) {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (suffix.hasPrefix("p") ? 12 : 0)
        }
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }

    /// Finds "7:30", "7.30", "7h30", "07 30", "730", "7am", "7:30 pm" or a lone hour like "at 7".
    static func time(in text: String) -> (hour: Int, minute: Int)? {
        let patterns = [
            #"\b(\d{1,2})\s*[:.h]\s*(\d{2})\s*(am|pm|a\.m\.|p\.m\.)?"#,
            #"\b(\d{1,2})\s*(am|pm|a\.m\.|p\.m\.)"#,
            #"\b(\d{3,4})\b"#,
            #"\bat\s+(\d{1,2})\b"#
        ]
        for (index, pattern) in patterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { continue }
            func group(_ i: Int) -> String? {
                guard i < match.numberOfRanges, let range = Range(match.range(at: i), in: text) else { return nil }
                return String(text[range])
            }
            var hour = 0, minute = 0
            var suffix: String?
            switch index {
            case 0:
                hour = Int(group(1) ?? "") ?? -1; minute = Int(group(2) ?? "") ?? -1; suffix = group(3)
            case 1:
                hour = Int(group(1) ?? "") ?? -1; suffix = group(2)
            case 2:
                guard let digits = group(1), let value = Int(digits) else { continue }
                hour = value / 100; minute = value % 100
            default:
                hour = Int(group(1) ?? "") ?? -1
            }
            if let suffix {
                let isPM = suffix.hasPrefix("p")
                guard (1...12).contains(hour) else { continue }
                hour = hour % 12 + (isPM ? 12 : 0)
            }
            if (0...23).contains(hour), (0...59).contains(minute) {
                return (hour, minute)
            }
        }
        return nil
    }
}

/// What the Companion knows when it answers.
public struct CompanionContext: Equatable, Sendable {
    public var name: String
    public var recovery: String
    public var sleepLine: String
    public var strain: String
    public var hrv: String
    public var bedtime: String
    public var alarm: String
    public var alarmIsOn: Bool
    public var isDemo: Bool

    public init(name: String = "", recovery: String = Format.missing, sleepLine: String = "", strain: String = Format.missing,
                hrv: String = Format.missing, bedtime: String = Format.missing, alarm: String = Format.missing,
                alarmIsOn: Bool = false, isDemo: Bool = false) {
        self.name = name
        self.recovery = recovery
        self.sleepLine = sleepLine
        self.strain = strain
        self.hrv = hrv
        self.bedtime = bedtime
        self.alarm = alarm
        self.alarmIsOn = alarmIsOn
        self.isDemo = isDemo
    }
}

public enum CompanionReply {
    /// Example requests shown as tappable chips.
    public static let suggestions = [
        "I slept from 23:30 to 7:15",
        "Set my alarm to 7:30",
        "Combine my last workouts",
        "How did I sleep?",
        "What's my recovery?",
        "What should I train today?",
        "How can I jump higher?",
        "When should I go to bed?"
    ]

    public static func greeting(name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let hello = trimmed.isEmpty ? "Hi" : "Hi \(trimmed)"
        return "\(hello). I can log, fix and combine activities, set your alarm and sleep goal, turn parts of Umbra on or off, and tell you how you slept and recovered. Changed your mind? Say \"undo\". Type it, say it, or tap an example below."
    }

    /// The reply after the action (if any) has been carried out.
    /// - Parameters:
    ///   - alarmText: the new alarm time, already formatted, for `.setAlarm`.
    ///   - detail: what was done, already formatted ("Sleep, 23:30–07:15"), for activity changes.
    public static func reply(to intent: CompanionIntent, context: CompanionContext, alarmText: String? = nil, detail: String? = nil) -> String {
        let demo = context.isDemo ? " (demo data)" : ""
        switch intent {
        case .setAlarm:
            return "Done. Your alarm is set for \(alarmText ?? context.alarm). It's saved to your band when it's connected."
        case .alarm(let on):
            return on ? "Alarm on, for \(context.alarm)." : "Alarm off. Your band won't wake you."
        case .setGoal(let goal):
            return "Sleep goal set to \(goal.title): \(Int((goal.fraction * 100).rounded()))% of the sleep you need."
        case .askRecovery:
            return context.recovery == Format.missing
                ? "No recovery yet today. It's worked out after your band records a night."
                : "Your recovery today is \(context.recovery)\(demo)."
        case .askSleep:
            return context.sleepLine.isEmpty || context.sleepLine == "No sleep recorded"
                ? "I don't have a night recorded yet."
                : "You slept \(context.sleepLine)\(demo)."
        case .askStrain:
            return context.strain == Format.missing ? "No strain recorded yet today." : "Your strain today is \(context.strain)\(demo)."
        case .askHRV:
            return context.hrv == Format.missing ? "No HRV yet. It's measured while you sleep." : "Last night your HRV was \(context.hrv) ms\(demo)."
        case .askBedtime:
            return context.alarmIsOn
                ? "To wake at \(context.alarm) rested, go to bed around \(context.bedtime)."
                : "Turn your alarm on and I'll work out your bedtime."
        case .logActivity(let kind, _, _, _, _):
            guard let detail else { return "I couldn't place those times. Try \"I slept from 23:30 to 7:15\"." }
            return "Added \(kind.title.lowercased()): \(detail). You can change it under My Day."
        case .deleteActivity:
            guard let detail else { return "I didn't find an activity to remove today." }
            return "Removed \(detail)."
        case .editActivity:
            return "Tell me the new times, like \"tennis from 18:00 to 19:30\", and I'll replace it. Or tap it under My Day to edit."
        case .greeting:
            return greeting(name: context.name)
        case .help:
            return "Try: \"I slept from 23:30 to 7:15\", \"tennis from 18:00 to 19:30\", \"delete my last nap\", \"combine my last workouts\", \"turn off the shopping list\", \"undo\", \"set my alarm to 6:45\", \"sleep goal peak\" or \"how did I sleep?\""
        case .unknown:
            return "I didn't get that yet. Try \"set my alarm to 7:30\" or \"how did I sleep?\""
        }
    }
}
