import Foundation

/// "It started 15 minutes earlier", "the end was 17:50 and I started 1h40 before that": better times for an activity
/// that's already on your day. Read and worked out in plain code: a small AI model can't be trusted with sums on a clock.
public struct ActivityFix: Equatable, Sendable {
    /// Which one, when you named it.
    public var kind: ActivitySummary.Kind?
    public var at: ClockTime?
    /// What it should become. What you don't mention stays.
    public var start: ClockTime?
    public var end: ClockTime?
    /// Minutes, below zero is earlier.
    public var startShift: Int?
    public var endShift: Int?
    public var minutes: Int?
    /// The muscles you named.
    public var focus: [GymFocus] = []
    /// "No, that's wrong": what the Coach changed before doesn't count.
    public var isCorrection = false
    /// "Didn't it start earlier?" without saying when: your heart rate has to tell.
    public var asksToCheck = false

    public var hasTimes: Bool { start != nil || end != nil || startShift != nil || endShift != nil || minutes != nil }

    // MARK: Reading

    /// nil when the message isn't about the times of an activity.
    /// - Parameter isFixing: the Coach just changed one, so "no, 10 minutes later" is about that.
    public static func read(_ text: String, isFixing: Bool) -> ActivityFix? {
        let lower = ActivityDialog.spokenTimes(ActivityDialog.normalize(text))
        guard let first = ActivityDialog.words(lower).first, !["how", "what", "why", "which", "when"].contains(first),
              !has(notAFix, in: lower) else { return nil }

        var fix = ActivityFix()
        fix.kind = ActivitySummary.Kind.find(in: lower)
        fix.focus = GymFocus.find(in: lower)
        let sides = Sides(lower)
        let clocks = fix.readLengths(lower, sides: sides)
        fix.readClocks(clocks, in: lower, sides: sides)

        let isStrongNo = has(wrong, in: lower)
        fix.isCorrection = isStrongNo || ["no", "nope", "nee"].contains(first)
        let namesOne = fix.kind != nil || has(#"\b(?:activity|workout|session|training|it)\b"#, in: lower)

        guard fix.hasTimes else {
            fix.asksToCheck = sides.mentionsStart && (namesOne || isFixing) && has(#"\b(?:earlier|sooner|late|eerder|te laat)\b"#, in: lower)
            return fix.asksToCheck || isStrongNo && isFixing ? fix : nil
        }
        if ["did", "was", "is", "are", "do", "does", "should"].contains(first) { return nil }
        let orders = fix.isCorrection || has(changeWords, in: lower)
        if fix.startShift != nil || fix.endShift != nil {
            // "The session was 10 minutes longer" needs no start or end.
            return isFixing || namesOne && (!sides.isEmpty || orders || fix.endShift != nil) ? fix : nil
        }
        // "I played tennis from 9 to 11" is a new one.
        if ActivityDialog.wantsToLog(text), !(fix.isCorrection && isFixing) { return nil }
        if orders { return !sides.isEmpty || namesOne ? fix : nil }
        return isFixing && (!sides.isEmpty || has(#"\b(?:activity|workout|session|training|it was|lasted)\b"#, in: lower)) ? fix : nil
    }

    /// A short yes to "Shall I start it there?".
    public static func isYes(_ text: String) -> Bool {
        let words = ActivityDialog.words(ActivityDialog.normalize(text))
        guard let first = words.first, words.count <= 5, !words.contains(where: ["no", "not", "don't", "but"].contains) else { return false }
        return ["yes", "yeah", "yep", "yup", "ok", "okay", "sure", "ja", "please", "do", "correct", "right"].contains(first)
    }

    /// Plans, reminders and comparisons.
    private static let notAFix = #"\b(?:alarm|wake me|tomorrow|morgen|remember|remind|bed|tonight|goal|better|usual(?:ly)?|should i|can i|will i|i want to|i wanna|i'd like to|(?:give|make|show|plan|build) (?:me|us)|suggest|recommend|recipe)\b|\bthan\b(?!\s+(?:that|it|this|the\s+log|you|umbra)\b)"#
    private static let wrong = #"\b(?:not (?:\w+ )?(?:correct|right|true)|isn't (?:correct|right)|wrong|incorrect|misunderst\w+|shouldn't have|klopt niet|fout)\b"#
    private static let changeWords = #"\b(?:change|move|shift|edit|fix|adjust|update|correct|make|set|actually|should (?:be|have|start|end)|needs to|verander|zet)\b"#
    /// Right before a time or length: "not 15 minutes from the end".
    private static let denied = #"\b(?:not|niet)\s+(?:(?:about|like|at|om)\s+)?$"#
    /// Right after a length. "mi\w*" also takes a mistyped "minitus".
    private static let afterLength = #"^\s*(?:mi\w*\s+)?(?:(before\s+(?:that|the\s+end|it\s+ended|then)|daarvoor)|(too\s+late|te\s+laat|late\b|earlier|sooner|before|eerder|vroeger)|(too\s+early|te\s+vroeg|early\b|later|after)|(longer|langer)|(shorter|korter)|from\s+the\s+(?:end|start))"#

    private typealias Clock = (time: ClockTime, role: ActivityDialog.Role, word: String, at: Int)

    /// "started", "the end was": what a time or length after it is about.
    private struct Sides {
        private let found: [(at: Int, isStart: Bool)]

        init(_ text: String) {
            let pattern = #"\b(?:(start(?:s|ed|ing|tijd)?|beg[ia]n(?:s|ning)?|begon(?:nen)?|begin(?:t|tijd))|end(?:s|ed|ing)?|finish(?:ed)?|stop(?:ped)?|einde?|eind(?:igde|tijd)|stopte)\b"#
            found = ActivityFix.matches(pattern, in: text).map { ($0.range.location, $0.range(at: 1).location != NSNotFound) }
        }

        var isEmpty: Bool { found.isEmpty }
        var mentionsStart: Bool { found.contains { $0.isStart } }
        /// The nearest one before a place in the text.
        func isStart(before place: Int) -> Bool? { found.last { $0.at < place }?.isStart }
        func isStart(near place: Int) -> Bool? { isStart(before: place) ?? found.first?.isStart }
    }

    /// Reads lengths and "15 minutes earlier". The first of each counts. Returns the clock times in what's left.
    private mutating func readLengths(_ text: String, sides: Sides) -> [Clock] {
        var rest = text
        var lengths: [(minutes: Int, range: NSRange)] = []
        while let found = ActivityDialog.duration(in: rest) {
            let range = NSRange(found.range, in: rest)
            lengths.append((found.minutes, range))
            // The same place in the text for everything after it.
            rest.replaceSubrange(found.range, with: String(repeating: " ", count: range.length))
        }
        let movesAll = Self.has(#"\b(?:move|shift|verplaats)\b"#, in: text)
        for (length, range) in lengths.sorted(by: { $0.range.location < $1.range.location }) {
            let whole = NSString(string: text)
            if Self.has(Self.denied, in: whole.substring(to: range.location)) { continue }
            guard let next = Self.matches(Self.afterLength, in: whole.substring(from: range.location + range.length)).first else {
                minutes = minutes ?? length
                continue
            }
            func says(_ group: Int) -> Bool { next.range(at: group).location != NSNotFound }
            if says(1) {
                minutes = minutes ?? length
            } else if says(2) || says(3) {
                let shift = says(2) ? -length : length
                let isStart = sides.isStart(near: range.location)
                if isStart != false { startShift = startShift ?? shift }
                if isStart == false || isStart == nil && movesAll { endShift = endShift ?? shift }
            } else if says(4) || says(5) {
                let more = says(4) ? length : -length
                if sides.isStart(before: range.location) == true { startShift = startShift ?? -more } else { endShift = endShift ?? more }
            }
        }
        return ActivityDialog.clockTimes(in: rest)
    }

    private mutating func readClocks(_ found: [Clock], in text: String, sides: Sides) {
        let whole = NSString(string: text)
        var clocks = found.filter { !Self.has(Self.denied, in: whole.substring(to: $0.at)) }
        // "Change the start from 13:20 to 13:00": only the second is new.
        if clocks.count == 2, clocks[0].word == "from", clocks[1].word == "to",
           Self.has(#"\b(?:change|move|shift|set|put)\b[^.]*?\b(?:start|end|begin)\w*\b[^.]*?\bfrom\b"#, in: text) {
            clocks = [(clocks[1].time, .unknown, "", clocks[1].at)]
        }
        for clock in clocks {
            let isLoose = ["", "at", "around", "about", "om", "rond"].contains(clock.word)
            if !isLoose {
                if clock.role == .end { end = end ?? clock.time } else { start = start ?? clock.time }
            } else if let isStart = sides.isStart(before: clock.at) {
                if isStart { start = start ?? clock.time } else { end = end ?? clock.time }
            } else if !clock.word.isEmpty, clocks.count > 1 || hasTimes {
                // "The one at 14:33 started ...": which one it is.
                at = at ?? clock.time
            } else if start != nil {
                end = end ?? clock.time
            } else {
                start = clock.time
            }
        }
    }

    // MARK: Working it out

    /// The new start and end. nil when they don't fit together.
    public func times(from oldStart: Date, to oldEnd: Date, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        var newStart = start.flatMap { ActivityPicker.nearest($0, to: oldStart, calendar: calendar) }
            ?? oldStart.addingTimeInterval(Double(startShift ?? 0) * 60)
        var newEnd = end.flatMap { ActivityPicker.nearest($0, to: oldEnd, calendar: calendar) }
            ?? oldEnd.addingTimeInterval(Double(endShift ?? 0) * 60)
        if let minutes {
            let length = Double(minutes) * 60
            let knowsStart = start != nil || startShift != nil, knowsEnd = end != nil || endShift != nil
            // Only a length: the end is usually right, a slow start is what Umbra misses.
            if knowsStart, !knowsEnd { newEnd = newStart.addingTimeInterval(length) } else if !knowsStart { newStart = newEnd.addingTimeInterval(-length) }
        }
        let total = newEnd.timeIntervalSince(newStart) / 60
        guard total >= 5, total <= 1440, newEnd <= now.addingTimeInterval(600) else { return nil }
        return (newStart, newEnd)
    }

    private static func matches(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func has(_ pattern: String, in text: String) -> Bool { !matches(pattern, in: text).isEmpty }
}
