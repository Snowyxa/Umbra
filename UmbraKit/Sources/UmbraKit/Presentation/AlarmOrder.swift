import Foundation

/// "Wake me at quarter past six", "no alarm tomorrow", "half an hour earlier": read by the app itself.
/// An AI on a phone gets clock times wrong too often, and a wrong alarm is worse than a wrong sentence.
public enum AlarmOrder: Equatable, Sendable {
    case set(hour: Int, minute: Int)
    /// Minutes, below zero is earlier.
    case shift(Int)
    case on, off

    /// nil when the message is about something else, asks something, or holds a second order: the AI reads those.
    public static func read(_ text: String) -> AlarmOrder? {
        let normal = ActivityDialog.normalize(text)
        let isPolite = has(#"^\s*(?:hey (?:umbra|coach),?\s*)?(?:please\s+)?(?:can|could|would|will) you\b"#, in: normal)
        if normal.hasSuffix("?"), !isPolite { return nil }
        let order = normal.replacingOccurrences(of: #"\b(?:hey umbra|hey coach|please|can you|could you|would you|will you)\b"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
        let words = ActivityDialog.words(order)
        guard let first = words.first, order.split(separator: " ").count <= 14, !questionWords.contains(first), !has(otherSubjects, in: order),
              has(#"\b(?:alarm|wake me|wake up|get me up|be up)\b"#, in: order) else { return nil }

        let times = wakeTimes(in: order)
        if has(#"\b(?:don't|do not|never)\b"#, in: order) {
            // "Don't wake me" is clear. "Don't turn off the alarm" is not an order to change something.
            let isClear = has(#"\b(?:don't|do not) (?:wake me|(?:set|need|want) (?:an|the|my|any) alarm)\b"#, in: order)
            return isClear && times.isEmpty ? .off : nil
        }
        let saysAlarm = words.contains("alarm"), isOrder = has(orderWords, in: order)
        if saysAlarm, times.isEmpty, has(#"\b(?:no alarm|without (?:an |the |my )?alarm|off|cancel|disable|deactivate|delete|remove|skip|stop)\b"#, in: order) {
            return .off
        }
        if has(length, in: order) {
            guard times.isEmpty, isOrder, let minutes = ActivityDialog.duration(in: order)?.minutes, minutes < 720 else { return nil }
            if has(#"\b(?:earlier|sooner)\b"#, in: order) { return .shift(-minutes) }
            return has(#"\blater\b"#, in: order) ? .shift(minutes) : nil
        }
        if times.count == 1, isOrder || first == "alarm" || has(#"\b(?:have|got) to (?:wake|get|be) up\b"#, in: order) {
            return .set(hour: times[0].hour, minute: times[0].minute)
        }
        if saysAlarm, times.isEmpty, isOrder, !words.contains("change"), has(#"\b(?:on|enable|activate)\b"#, in: order) { return .on }
        return nil
    }

    /// The time the AI wants, held against what was really said. "Quarter past six" is 6:15 and never 18:15.
    /// nil when nobody said such a time.
    public static func checked(hour: Int, minute: Int, said text: String) -> ClockTime? {
        let times = wakeTimes(in: text)
        if let same = times.first(where: { $0.hour == hour && $0.minute == minute }) { return same }
        if let half = times.first(where: { $0.minute == minute && abs($0.hour - hour) == 12 }) { return half }
        return times.count == 1 && !has(length, in: ActivityDialog.normalize(text)) ? times[0] : nil
    }

    /// Moments of the day as times to wake up: "6" is the morning, unless it says something else.
    static func wakeTimes(in text: String) -> [ClockTime] {
        // For an alarm "ten to seven" is 6:50. (For a workout it could be from ten until seven, so `spokenTimes` leaves it.)
        let said = ActivityDialog.normalize(text).replacingOccurrences(of: minutesTo, with: "$1 before ", options: .regularExpression)
        // Lengths go first: the 8 in "8 hours" is no time.
        let lower = ActivityDialog.spokenTimes(said).replacingOccurrences(of: length, with: " ", options: .regularExpression)
        guard let regex = try? NSRegularExpression(pattern: moment) else { return [] }
        var found: [ClockTime] = []
        for match in regex.matches(in: lower, range: NSRange(lower.startIndex..., in: lower)) {
            func group(_ i: Int) -> String? { Range(match.range(at: i), in: lower).map { String(lower[$0]) } }
            guard let hourText = group(2), var hour = Int(hourText) ?? hourWords[hourText], hour <= 23 else { continue }
            let minutes = group(3) ?? group(4), part = group(5) ?? ""
            // A lone number ("5 sets") isn't a time.
            guard group(1) != nil || minutes != nil || !part.isEmpty else { continue }
            if hour <= 12 {
                if part.hasPrefix("p") || part.contains("evening") || part.contains("afternoon") {
                    hour = hour % 12 + 12
                } else if part.hasPrefix("a") || part.contains("morning") {
                    hour %= 12
                }
            }
            let time = ClockTime(hour: hour, minute: minutes.flatMap { Int($0) } ?? 0, isExact: true)
            if !found.contains(time) { found.append(time) }
        }
        if has(#"\bnoon\b"#, in: lower) { found.append(ClockTime(hour: 12, minute: 0, isExact: true)) }
        return found
    }

    // MARK: Words

    private static let hourWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
                                    "ten": 10, "eleven": 11, "twelve": 12]
    private static let moment = #"(?:\b(at|for|to|by|around|about|until|till|from|before)\s+)?(?<![\d:.])\b(\d{1,2}|"#
        + hourWords.keys.sorted().joined(separator: "|")
        + #")\b(?:\s*[:.h]\s*([0-5]\d)\b|\s+([0-5]\d)\b(?!\s*[:.]))?\s*(am\b|pm\b|a\.m\.?|p\.m\.?|o'clock|in the morning|in the evening|in the afternoon)?"#
    private static let minutesTo = #"(?<!from )\b(five|ten|quarter|twenty|5|10|15|20|25)\s+(?:min(?:ute)?s?\s+)?to\s+(?=(\d{1,2}|"#
        + hourWords.keys.sorted().joined(separator: "|") + #")\b)"#
    private static let length = #"\b(?:half an? hour|quarter of an hour|(?:\d+(?:[.,]\d+)?\s*|(?:an?|one|two|three|four|five|six|seven|eight|nine|ten|fifteen|twenty|thirty|forty)\s+)(?:and a half\s*)?(?:h|hrs?|hours?|m|mins?|minutes?))\b"#
    private static let orderWords = #"\b(?:set|put|change|move|make|switch|turn|give|need|want|use|cancel|disable|enable|delete|remove|stop|skip|get me up|wake me|activate|deactivate)\b"#
    /// Something that already happened, a second order, or how hard the band buzzes.
    private static let otherSubjects = #"\b(?:woke|went off|didn't|yesterday|and|but|then|plus|nap|goal|strong\w*|soft\w*|light\w*|hard\w*|maximum|standard|buzz\w*|vibrat\w*)\b"#
    private static let questionWords: Set<String> = ["what", "when", "is", "did", "does", "do", "how", "why", "should", "was", "which", "who", "are", "if"]

    private static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
