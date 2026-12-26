import Foundation

/// Logging an activity by chat, step by step, without guessing.
///
/// The app reads what it can from each message (what, when it started, when it ended or how long),
/// keeps it in an `ActivityDraft`, and asks one short question for whatever is still missing.
/// This runs in plain code, so it's instant and always asks the right question; the AI is only
/// used for things this can't handle.
public struct ClockTime: Equatable, Sendable {
    public var hour: Int
    public var minute: Int
    /// True when the time can't mean two things: "17:00", "5pm", "07:30". "5" or "5:30" could be morning or evening.
    public var isExact: Bool

    public init(hour: Int, minute: Int, isExact: Bool) {
        self.hour = hour
        self.minute = minute
        self.isExact = isExact
    }

    /// The hours this could mean: "5" is 5:00 or 17:00.
    var possibleHours: [Int] {
        isExact || hour == 0 || hour >= 12 ? [hour] : [hour, hour + 12]
    }
}

public struct ActivityDraft: Equatable, Sendable {
    public var kind: ActivitySummary.Kind?
    public var start: ClockTime?
    public var end: ClockTime?
    public var durationMinutes: Int?
    /// The muscles you said you trained.
    public var focus: [GymFocus] = []
    public var wasYesterday = false
    /// We already asked what it was; a vague answer ("a workout") is then accepted.
    public var askedKind = false

    public init(kind: ActivitySummary.Kind? = nil, start: ClockTime? = nil, end: ClockTime? = nil, durationMinutes: Int? = nil) {
        self.kind = kind
        self.start = start
        self.end = end
        self.durationMinutes = durationMinutes
    }

    public var isEmpty: Bool { kind == nil && start == nil && end == nil && durationMinutes == nil }

    /// Fills in what `newer` found, keeping what we already had otherwise.
    public func merged(with newer: ActivityDraft) -> ActivityDraft {
        var result = self
        if let kind = newer.kind, kind != .activity || result.kind == nil { result.kind = kind }
        if let start = newer.start { result.start = start }
        if let end = newer.end { result.end = end; if newer.durationMinutes == nil { result.durationMinutes = nil } }
        if let minutes = newer.durationMinutes { result.durationMinutes = minutes; if newer.end == nil { result.end = nil } }
        if !newer.focus.isEmpty { result.focus = newer.focus }
        if newer.wasYesterday { result.wasYesterday = true }
        return result
    }
}

public enum ActivityDialog {
    /// What the app asked last, so a bare answer ("5pm", "2 hours") lands in the right place.
    public enum Question: Equatable, Sendable {
        case kind, start, length

        public func text(for kind: ActivitySummary.Kind?) -> String {
            let resting = kind == .sleep || kind == .nap
            switch self {
            case .kind: return "What was it? For example weights, running, tennis or a walk."
            case .start: return resting ? "What time did you fall asleep?" : "What time did you start?"
            case .length: return resting ? "And when did you wake up?" : "How long did it last? Or tell me when you finished."
            }
        }
    }

    public enum Step: Equatable, Sendable {
        case ask(Question)
        case done(kind: ActivitySummary.Kind, start: Date, end: Date)
        /// The times don't fit together (it would end in the future, or last longer than a day).
        case impossible
    }

    // MARK: Does the user want to log something?

    /// "Log a gym workout around 5pm", "I played tennis for 2 hours", "I napped from 2 to 3".
    /// Questions ("how did I sleep?") and edits ("the run was wrong") are left to the rest of the Companion.
    public static func wantsToLog(_ text: String) -> Bool {
        let lower = normalize(text)
        let tokens = words(lower)
        guard let first = tokens.first else { return false }
        if ["delete", "remove", "undo", "change", "edit", "move", "fix"].contains(where: lower.contains) { return false }
        // "Combine those, I trained chest" is about activities that are already there.
        if CombineRequest.read(text) != nil { return false }
        let asks = ["how", "what", "why", "which", "when", "should", "was", "is", "are", "do", "does"].contains(first)
        let logVerb = ["log", "add", "track", "record", "save", "note"].contains(where: tokens.contains)
        if asks && !logVerb { return false }
        let mentionsSomething = ActivitySummary.Kind.find(in: lower) != nil || ["session", "exercise"].contains(where: tokens.contains)
        if logVerb { return mentionsSomething }

        let didSomething = ["worked out", "work out", "i did", "did a", "did some", "i played", "played", "went for", "went to the gym",
                            "trained", "i ran", "ran ", "cycled", "biked", "swam", "hiked", "walked", "lifted", "had a workout",
                            "had a session", "i was at the gym", "at the gym"].contains(where: lower.contains)
        let rested = ["slept", "napped", "took a nap", "had a nap", "went to bed", "fell asleep", "woke up"].contains(where: lower.contains)
        let found = read(lower, expecting: nil)
        let hasTimes = found.start != nil || found.end != nil || found.durationMinutes != nil
        if didSomething { return mentionsSomething || hasTimes || !GymFocus.find(in: lower).isEmpty }
        // "I slept badly" is chat; "I slept from 23:30 to 7" is a log.
        if rested { return hasTimes }
        return false
    }

    /// "Cancel", "never mind": drop what we were logging.
    public static func isCancel(_ text: String) -> Bool {
        let lower = normalize(text)
        return ["cancel", "never mind", "nevermind", "forget it", "stop", "laat maar", "doesn't matter", "no thanks"].contains(where: lower.contains)
    }

    // MARK: Checking the AI

    /// True when the text gives any time or length: a number, "noon", "half an hour", "two hours".
    /// Used to stop an AI from logging an activity with times the user never said.
    public static func mentionsTime(_ text: String) -> Bool {
        let lower = normalize(text)
        if lower.contains(where: \.isNumber) { return true }
        let words = Set(lower.split(whereSeparator: { !$0.isLetter }).map(String.init))
        let timeWords: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                                      "eleven", "twelve", "half", "quarter", "noon", "midnight", "hour", "hours",
                                      "minutes", "uur", "kwartier", "middag", "middernacht"]
        return !words.isDisjoint(with: timeWords)
    }

    /// True when the text really names this moment: "5pm", "from 5", "noon". A length doesn't count, and neither does
    /// a time the AI worked out itself: it's bad at that.
    public static func said(_ time: ClockTime, in text: String) -> Bool {
        var lower = spokenTimes(normalize(text))
        while let found = duration(in: lower) { lower.replaceSubrange(found.range, with: " ") }
        let isSame = { (said: ClockTime) in said.minute == time.minute && !Set(said.possibleHours).isDisjoint(with: time.possibleHours) }
        if clockTimes(in: lower).contains(where: { isSame($0.time) }) { return true }
        let named = ["noon": 12, "middag": 12, "midnight": 0, "middernacht": 0].merging(hourWords) { first, _ in first }
        return lower.split { !$0.isLetter && !$0.isNumber && $0 != ":" }.contains { word in
            (named[String(word)] ?? Int(word)).map { (0...23).contains($0) && isSame(ClockTime(hour: $0, minute: 0, isExact: false)) } ?? false
        }
    }

    // MARK: Reading a message

    /// Everything about an activity this message mentions.
    /// `expecting` is the question we just asked, so "5" can mean 5 o'clock or 5 minutes depending on it.
    public static func read(_ text: String, expecting: Question?) -> ActivityDraft {
        var lower = spokenTimes(normalize(text))
        var draft = ActivityDraft()
        draft.kind = ActivitySummary.Kind.find(in: lower)
        draft.focus = GymFocus.find(in: lower)
        draft.wasYesterday = ["yesterday", "gisteren"].contains(where: lower.contains)
        // "I did biceps" is the gym, unless it's only an answer to when or how long.
        if expecting == nil || expecting == .kind, draft.kind == nil || draft.kind == .activity, !draft.focus.isEmpty { draft.kind = .weightlifting }

        // Durations first, so "2 hours" isn't read as 2 o'clock. Found text is blanked out.
        if let found = duration(in: lower) {
            draft.durationMinutes = found.minutes
            let blank = String(repeating: " ", count: lower.distance(from: found.range.lowerBound, to: found.range.upperBound))
            lower.replaceSubrange(found.range, with: blank)
        }

        let times = clockTimes(in: lower)
        for found in times {
            switch found.role {
            case .start: if draft.start == nil { draft.start = found.time } else if draft.end == nil { draft.end = found.time }
            case .end: draft.end = found.time
            case .unknown:
                if expecting == .length, draft.end == nil, draft.start == nil {
                    draft.end = found.time
                } else if draft.start == nil {
                    draft.start = found.time
                } else if draft.end == nil {
                    draft.end = found.time
                }
            }
        }

        // A bare number answers the question we asked: "5" → 5 o'clock, "2" → 2 hours.
        if times.isEmpty, draft.durationMinutes == nil, let number = bareNumber(lower) {
            switch expecting {
            case .start?: if (0...23).contains(number) { draft.start = ClockTime(hour: number, minute: 0, isExact: number >= 13 || number == 0) }
            case .length?: draft.durationMinutes = number <= 6 ? number * 60 : number
            default: break
            }
        }
        return draft
    }

    // MARK: What next?

    /// Asks for whatever is missing, or works out the real start and end once everything is there.
    public static func next(_ draft: ActivityDraft, now: Date, calendar: Calendar) -> Step {
        guard let kind = draft.kind, kind != .activity || draft.askedKind else { return .ask(.kind) }
        guard let start = draft.start else { return .ask(.start) }
        guard draft.end != nil || draft.durationMinutes != nil else { return .ask(.length) }

        let limit = now.addingTimeInterval(600)
        var best: (start: Date, end: Date)?
        for startDate in recentDates(for: start, before: limit, calendar: calendar) {
            let endDate: Date?
            if let minutes = draft.durationMinutes {
                endDate = startDate.addingTimeInterval(Double(minutes) * 60)
            } else if let end = draft.end {
                // The first time that clock time comes after the start.
                endDate = recentDates(for: end, before: startDate.addingTimeInterval(86_400), calendar: calendar)
                    .filter { $0 > startDate }
                    .min()
            } else {
                endDate = nil
            }
            guard let endDate, endDate <= limit, endDate.timeIntervalSince(startDate) <= 86_400,
                  endDate.timeIntervalSince(startDate) >= 5 * 60 else { continue }
            // The most recent fit wins: "5" said at 1:30 at night means 17:00 yesterday.
            if best == nil || startDate > best!.start { best = (startDate, endDate) }
        }
        guard let best else { return .impossible }
        return .done(kind: kind, start: best.start, end: best.end)
    }

    // MARK: - Pieces

    static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "5 before 2", "ten past four", "quarter to 3" as clock times: "1:55", "4:10", "2:45".
    /// "5 to 7" stays as it is: that's from five until seven.
    static func spokenTimes(_ text: String) -> String {
        let small = ["five": 5, "ten": 10, "quarter": 15, "kwart": 15, "twenty": 20, "vijf": 5, "tien": 10]
        let hours = Self.hourWords
        let hourWords = hours.keys.sorted().joined(separator: "|")
        let patterns = [
            #"\b(?:a\s+)?(\d{1,2}|five|ten|quarter|kwart|twenty|vijf|tien)\s+(?:min(?:ute)?s?\s+)?(before|past|voor|over)\s+(\d{1,2}|"# + hourWords + #")\b(?!\s*[:.h]\s*\d)"#,
            #"\b(?:a\s+)?(quarter)\s+(to)\s+(\d{1,2}|"# + hourWords + #")\b"#,
            #"\b(half)\s+(past)\s+(\d{1,2}|"# + hourWords + #")\b"#
        ]
        var result = dictatedMinutes(text)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: result, range: NSRange(result.startIndex..., in: result)).reversed() {
                guard let whole = Range(match.range, in: result), let first = Range(match.range(at: 1), in: result),
                      let word = Range(match.range(at: 2), in: result), let last = Range(match.range(at: 3), in: result) else { continue }
                let amount = String(result[first]), hourText = String(result[last])
                guard let minutes = amount == "half" ? 30 : Int(amount) ?? small[amount], (1...30).contains(minutes),
                      let hour = Int(hourText) ?? hours[hourText], (0...23).contains(hour) else { continue }
                let isAfter = ["past", "over"].contains(String(result[word]))
                // "5 before 1" is 12:55 on the clock.
                let before = hour == 1 ? 12 : (hour + 23) % 24
                let time = isAfter ? (hour, minutes) : (before, 60 - minutes)
                result.replaceSubrange(whole, with: "\(time.0):" + (time.1 < 10 ? "0" : "") + "\(time.1)")
            }
        }
        return result
    }

    private static let hourWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
                                    "ten": 10, "eleven": 11, "twelve": 12]

    /// Dictation writes a quarter to three as "2 p.m. 45". That becomes "14:45".
    private static func dictatedMinutes(_ text: String) -> String {
        let pattern = #"\b(\d{1,2})\s*([ap])\.?m\.?\s+([0-5]\d)\b(?!\s*(?:m|h|:|%|kg|kcal|bpm|sets|reps))"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let whole = Range(match.range, in: result), let hourRange = Range(match.range(at: 1), in: result),
                  let half = Range(match.range(at: 2), in: result), let minutes = Range(match.range(at: 3), in: result),
                  let hour = Int(result[hourRange]), (1...12).contains(hour) else { continue }
            result.replaceSubrange(whole, with: "\(hour % 12 + (result[half] == "p" ? 12 : 0)):\(result[minutes])")
        }
        return result
    }

    static func words(_ text: String) -> [String] {
        text.split { !$0.isLetter && $0 != "'" }.map(String.init)
    }

    /// Times of day this clock time had in the last two days, before `limit`.
    static func recentDates(for time: ClockTime, before limit: Date, calendar: Calendar) -> [Date] {
        var dates: [Date] = []
        for hour in time.possibleHours where hour < 24 {
            for daysBack in 0...2 {
                guard let day = calendar.date(byAdding: .day, value: -daysBack, to: limit),
                      let date = calendar.date(bySettingHour: hour, minute: time.minute, second: 0, of: day),
                      date <= limit else { continue }
                dates.append(date)
            }
        }
        return dates
    }

    private static let numberWords: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "half": 0.5, "een": 1, "twee": 2, "drie": 3, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40
    ]

    /// "for 2 hours", "1.5h", "90 min", "an hour and a half", "half an hour", "1h30", "2 uur".
    static func duration(in text: String) -> (minutes: Int, range: Range<String.Index>)? {
        let patterns: [(String, (Match) -> Double?)] = [
            // "an hour and a half", "two and a half hours"
            (#"\b(an?|one|two|three|four|\d+)\s+(?:hours?\s+)?and\s+a\s+half(?:\s+hours?)?"#, { m in
                guard let n = m.number(1) else { return nil }
                return n * 60 + 30
            }),
            (#"\bhalf\s+an?\s+hour\b"#, { _ in 30 }),
            (#"\b(?:quarter\s+of\s+an\s+hour|kwartier)\b"#, { _ in 15 }),
            // "1h30", "1 h 30 min", "2 hours 15 minutes", "an hour and 30". Not "an hour 17:00".
            (#"\b(\d{1,2}|an?|one|two|three)\s*(?:h|hrs?|hours?|uur|u)\s*(?:and\s*)?(\d{1,2})\s*(?:m|mins?|minutes?|minuten)?\b(?!\s*[:.]\s*\d)"#, { m in
                guard let h = m.number(1), let mins = m.number(2), mins < 60 else { return nil }
                // "17h30" is a clock time, not a duration.
                if h > 4, !m.text.hasPrefix("for") { return nil }
                return h * 60 + mins
            }),
            // "2 hours", "1.5h", "an hour", "two hours", "2 uur"
            (#"\b(\d+(?:[.,]\d+)?|an?|one|two|three|four|five|six|een|twee|drie)\s*(?:h|hrs?|hours?|uur|u)\b"#, { m in
                guard let n = m.number(1), n > 0, n <= 24 else { return nil }
                // "17h" or "19u" is a clock time; "for 7h" or "7 hours" is a duration.
                let spelledOut = m.text.contains("hour") || m.text.contains("uur") || m.text.contains("hr")
                if n > 6, !spelledOut, !m.text.hasPrefix("for") { return nil }
                return n * 60
            }),
            // "90 min", "45 minutes", "fifteen minutes"
            (#"\b(\d{1,3}|five|ten|fifteen|twenty|thirty|forty)\s*(?:m|mins?|minutes?|minuten)\b"#, { m in
                guard let n = m.number(1), n >= 5 else { return nil }
                return n
            })
        ]
        for (pattern, value) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for result in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(result.range, in: text) else { continue }
                // Include a "for" right before, so "17h30" checks work and "for" isn't read as anything else.
                let before = text[..<range.lowerBound].suffix(4)
                let match = Match(text: (before.hasPrefix("for") ? "for " : "") + text[range], result: result, source: text)
                if let minutes = value(match), minutes >= 5, minutes <= 24 * 60 {
                    return (Int(minutes.rounded()), range)
                }
            }
        }
        return nil
    }

    struct Match {
        let text: String
        let result: NSTextCheckingResult
        let source: String

        func number(_ group: Int) -> Double? {
            guard group < result.numberOfRanges, let range = Range(result.range(at: group), in: source) else { return nil }
            let word = String(source[range]).replacingOccurrences(of: ",", with: ".")
            return Double(word) ?? ActivityDialog.numberWords[word]
        }
    }

    enum Role { case start, end, unknown }

    /// Clock times with what they probably are: "around 5pm" (start), "until 7" (end), "17:00" (unknown).
    /// `word` is the one in front ("around"), `at` its place in the text.
    static func clockTimes(in text: String) -> [(time: ClockTime, role: Role, word: String, at: Int)] {
        let startWords = #"from|at|around|about|since|starting(?:\s+at)?|started(?:\s+at)?|began(?:\s+at)?|om|vanaf|rond"#
        let endWords = #"until|till|til|to|ended(?:\s+at)?|finished(?:\s+at)?|stopped(?:\s+at)?|done\s+at|-|–|—|tot"#
        let pattern = #"(?:\b("# + startWords + #")\s+|("# + endWords + #")\s*)?\b(\d{1,2})(?:\s*[:.h]\s*(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.|uur|u\b|o'clock)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var found: [(time: ClockTime, role: Role, word: String, at: Int)] = []
        for result in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            func group(_ i: Int) -> String? {
                guard i < result.numberOfRanges, let range = Range(result.range(at: i), in: text) else { return nil }
                return String(text[range])
            }
            guard let hourText = group(3), var hour = Int(hourText) else { continue }
            let minute = Int(group(4) ?? "0") ?? 0
            let suffix = group(5)
            let role: Role = group(1) != nil ? .start : (group(2) != nil ? .end : .unknown)
            // A lone number with nothing around it ("5 sets") isn't a time.
            guard group(4) != nil || suffix != nil || role != .unknown else { continue }
            var exact = hour >= 13 || hour == 0 || hourText.hasPrefix("0")
            if let suffix, suffix.hasPrefix("a") || suffix.hasPrefix("p") {
                guard (1...12).contains(hour) else { continue }
                hour = hour % 12 + (suffix.hasPrefix("p") ? 12 : 0)
                exact = true
            }
            guard (0...23).contains(hour), (0...59).contains(minute) else { continue }
            found.append((ClockTime(hour: hour, minute: minute, isExact: exact), role, group(1) ?? group(2) ?? "", result.range(at: 3).location))
        }
        return found
    }

    /// The whole reply is just a number: "5", "about 2", "2?".
    static func bareNumber(_ text: String) -> Int? {
        let cleaned = text.replacingOccurrences(of: #"^(about|around|like|maybe|ongeveer)\s+"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ?!.~"))
        if let n = Int(cleaned) { return n }
        if let word = numberWords[cleaned], word >= 1 { return Int(word) }
        return nil
    }
}
