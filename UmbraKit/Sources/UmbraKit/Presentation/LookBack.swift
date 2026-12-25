import Foundation

/// Answers about earlier days, worked out here and not by the AI: a small model makes up numbers, arithmetic doesn't.
/// The Coach gets these lines next to the question and only has to put them into words.
public enum LookBack {
    // MARK: What can be looked up

    struct Metric {
        let name: String
        let stems: [String]
        /// nil when neither way is better.
        let higherIsBetter: Bool?
        /// Still growing during the day, so today isn't compared yet.
        var grows = false
        let value: (DaySummary) -> Double?
        let text: (Double) -> String
    }

    static let metrics: [Metric] = [
        Metric(name: "recovery", stems: ["recover", "herstel"], higherIsBetter: true, value: \.recovery, text: { Format.percent($0) }),
        Metric(name: "sleep", stems: ["sleep", "slept", "slaap", "geslapen"], higherIsBetter: true, value: \.sleepHours, text: Insights.duration),
        Metric(name: "HRV", stems: ["hrv"], higherIsBetter: true, value: \.hrv, text: { "\(Int($0.rounded())) ms" }),
        Metric(name: "resting heart rate", stems: ["resting", "rhr", "pulse"], higherIsBetter: false, value: \.restingHeartRate,
               text: { "\(Int($0.rounded())) bpm" }),
        Metric(name: "strain", stems: ["strain"], higherIsBetter: nil, grows: true, value: \.dayStrain, text: { Format.oneDecimal($0) }),
        Metric(name: "stress", stems: ["stress"], higherIsBetter: false, grows: true, value: \.averageStress, text: { Format.oneDecimal($0) }),
        Metric(name: "calories", stems: ["calor", "kcal"], higherIsBetter: nil, grows: true, value: \.calories, text: { "\(Int($0.rounded())) kcal" }),
        Metric(name: "steps", stems: ["step", "stappen"], higherIsBetter: nil, grows: true, value: { $0.steps.map(Double.init) },
               text: { "\(Int($0.rounded()))" }),
        Metric(name: "breathing", stems: ["breath", "respirat"], higherIsBetter: nil, value: \.respiratoryRate, text: { "\(Format.oneDecimal($0)) a minute" })
    ]

    // MARK: Reading the question

    enum Question: Equatable {
        case lowest, highest, worst, best
        /// This many days against the same number before them.
        case compare(days: Int)
        case why, workout
        /// 1 = Sunday, like `Calendar`.
        case weekday(Int)
        case yesterday
    }

    static func questions(in text: String) -> [Question] {
        let lower = text.lowercased()
        let words = Set(ActivityDialog.words(lower))
        func has(_ list: String...) -> Bool { !words.isDisjoint(with: list) }
        // Orders and advice ("put gym on tuesday", "what should I do this week") aren't about earlier days.
        if has("should", "plan", "put", "add", "log", "set", "remember", "delete", "change", "combine", "tomorrow")
            || lower.contains("how can") || lower.contains("how do i") { return [] }

        // "What's on this week?" and "What helps my tennis?" look ahead, so they need a word that looks back.
        let looksBack = has("was", "were", "did", "went", "been", "last", "latest", "explain", "review", "feedback", "compared", "compare", "vorige")
        let namesNumber = words.contains { word in metrics.contains { $0.stems.contains { word.hasPrefix($0) } } }

        var found: [Question] = []
        if has("why", "waarom") { found.append(.why) }
        if has("lowest", "least", "laagste", "minst") { found.append(.lowest) }
        if has("highest", "most", "hoogste", "meest") { found.append(.highest) }
        if has("worst", "slechtste") { found.append(.worst) }
        if has("best", "beste") { found.append(.best) }
        let isTrend = has("lately", "trend", "trends", "compared", "average", "improving", "improved", "progress")
        if has("month", "months", "monthly", "maand"), looksBack || namesNumber || isTrend {
            found.append(.compare(days: 15))
        } else if isTrend || has("week", "weeks", "weekly", "weken") && (looksBack || namesNumber) {
            found.append(.compare(days: 7))
        }
        if looksBack, has("workout", "session", "training", "match", "game") || sport(in: lower) != nil { found.append(.workout) }
        if looksBack {
            let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            if let index = days.firstIndex(where: words.contains) { found.append(.weekday(index + 1)) }
        }
        if looksBack || has("how", "what", "about"), has("yesterday", "gisteren") { found.append(.yesterday) }
        return found
    }

    private static func sport(in text: String) -> ActivitySummary.Kind? {
        ActivitySummary.Kind.find(in: text).flatMap { $0.isRest || $0 == .activity ? nil : $0 }
    }

    // MARK: The answer

    /// The facts for a question, one per line. Empty when it isn't about earlier days, a workout or a reason.
    /// - Parameter history: the days before today, in any order.
    public static func facts(for question: String, today: DaySummary?, history: [DaySummary], calendar: Calendar) -> String {
        let asked = questions(in: question)
        guard !asked.isEmpty else { return "" }
        let days = ([today].compactMap { $0 } + history).sorted { $0.day > $1.day }
        guard let newest = days.first?.day else { return "" }
        let words = ActivityDialog.words(question.lowercased())
        let named = metrics.filter { metric in words.contains { word in metric.stems.contains { word.hasPrefix($0) } } }

        var lines: [String] = []
        for ask in asked {
            switch ask {
            case .lowest, .highest, .worst, .best:
                lines += named.compactMap { extreme(ask, $0, days: days, today: today?.day, calendar: calendar) }
            case .compare(let length):
                lines += compare(named, length: length, days: days, newest: newest, isToday: today != nil, calendar: calendar)
            case .why:
                // "Why does my knee hurt?" is for the body rules, not for these numbers.
                let isTired = words.contains { word in word == "moe" || ["tired", "fatigue", "exhaust", "energy", "drained"].contains { word.hasPrefix($0) } }
                if let today, isTired || !named.isEmpty { lines += reasons(today: today, history: history, calendar: calendar) }
            case .workout:
                let wanted = sport(in: question.lowercased())
                func latest(in day: DaySummary) -> ActivitySummary? {
                    day.activities.filter { !$0.kind.isRest && (wanted == nil || $0.kind == wanted) }.max { $0.start < $1.start }
                }
                if let day = days.first(where: { latest(in: $0) != nil }), let activity = latest(in: day) {
                    let next = days.first { $0.day == day.day.adding(days: 1, calendar: calendar) }
                    lines.append("Latest \(activity.kind.title.lowercased()), \(name(day.day, calendar)), \(activity.durationMinutes) min:")
                    if let found = review(activity, day: day, earlier: days.filter { $0.day < day.day }, next: next, isToday: day.day == today?.day) {
                        lines += found.lines + ["Tip: " + found.tip]
                    } else {
                        lines.append("No heart rate was recorded, so there is no strain to explain.")
                    }
                } else {
                    lines.append("No \(wanted?.title.lowercased() ?? "workout") in the last \(days.count) days.")
                }
            case .weekday(let weekday):
                if let day = days.first(where: { $0.day != today?.day && calendar.component(.weekday, from: $0.day.startDate(in: calendar)) == weekday }),
                   day.day >= newest.adding(days: -7, calendar: calendar) {
                    lines.append(describe(day, calendar))
                } else {
                    lines.append("Nothing recorded on that day in the last week.")
                }
            case .yesterday:
                let key = (today?.day ?? newest).adding(days: today == nil ? 0 : -1, calendar: calendar)
                lines.append(days.first { $0.day == key }.map { describe($0, calendar) } ?? "Nothing recorded yesterday.")
            }
        }
        // Room is limited: every word the model reads costs memory (see `CoachBudget`).
        var result = ""
        for line in lines where result.count + line.count < 1300 { result += (result.isEmpty ? "" : "\n") + line }
        return result
    }

    private static func extreme(_ ask: Question, _ metric: Metric, days: [DaySummary], today: DayKey?, calendar: Calendar) -> String? {
        let wantsLow: Bool
        switch ask {
        case .lowest: wantsLow = true
        case .highest: wantsLow = false
        case .worst: wantsLow = metric.higherIsBetter ?? false
        default: wantsLow = !(metric.higherIsBetter ?? true)
        }
        let values = days.filter { !(metric.grows && $0.day == today) }.compactMap { day in metric.value(day).map { (day.day, $0) } }
        guard values.count >= 2, let found = wantsLow ? values.min(by: { $0.1 < $1.1 }) : values.max(by: { $0.1 < $1.1 }) else {
            return "Not enough days with \(metric.name) yet."
        }
        return "\(wantsLow ? "Lowest" : "Highest") \(metric.name) of the \(values.count) days recorded lately: \(metric.text(found.1)) on \(name(found.0, calendar))."
    }

    private static func compare(_ named: [Metric], length: Int, days: [DaySummary], newest: DayKey, isToday: Bool, calendar: Calendar) -> [String] {
        let chosen = named.isEmpty ? metrics.filter { ["recovery", "sleep", "HRV", "resting heart rate", "strain"].contains($0.name) } : named
        func window(_ from: Int, skipToday: Bool) -> [DaySummary] {
            let end = newest.adding(days: -from - (skipToday ? 1 : 0), calendar: calendar)
            let start = end.adding(days: -(length - 1), calendar: calendar)
            return days.filter { $0.day >= start && $0.day <= end }
        }
        var lines: [String] = []
        for metric in chosen {
            let skip = metric.grows && isToday
            let recent = window(0, skipToday: skip).compactMap(metric.value)
            let before = window(length, skipToday: skip).compactMap(metric.value)
            guard recent.count >= 3, let now = Statistics.mean(recent) else { continue }
            var line = "\(metric.name.prefix(1).uppercased())\(metric.name.dropFirst()): \(metric.text(now))"
            if before.count >= 3, let then = Statistics.mean(before) {
                line += ", was \(metric.text(then))"
                let share = then == 0 ? 0 : (now - then) / then
                line += abs(share) < 0.03 ? " (about the same)" : share > 0 ? " (higher now)" : " (lower now)"
            } else {
                line += ", not enough days before that to compare"
            }
            lines.append(line + ".")
        }
        guard !lines.isEmpty else { return ["Not enough days yet to compare."] }
        lines.insert("Averages of the last \(length) days, against the \(length) days before:", at: 0)
        if named.isEmpty {
            func count(_ days: [DaySummary]) -> Int { days.flatMap(\.activities).filter { !$0.kind.isRest }.count }
            lines.append("Workouts: \(count(window(0, skipToday: false))), was \(count(window(length, skipToday: false))).")
        }
        return lines
    }

    private static func describe(_ day: DaySummary, _ calendar: Calendar) -> String {
        var parts = metrics.prefix(5).compactMap { metric in metric.value(day).map { "\(metric.name) \(metric.text($0))" } }
        let workouts = day.activities.filter { !$0.kind.isRest }.map { "\($0.kind.title.lowercased()) \($0.durationMinutes) min" }
        parts.append(workouts.isEmpty ? "no workouts" : workouts.joined(separator: ", "))
        return "\(name(day.day, calendar)): \(parts.joined(separator: ", "))."
    }

    /// "Tuesday 16 December".
    static func name(_ day: DayKey, _ calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEEE d MMMM"
        return formatter.string(from: day.startDate(in: calendar))
    }

    // MARK: Why

    /// What was different last night and yesterday, against your own normal.
    static func reasons(today: DaySummary, history: [DaySummary], calendar: Calendar) -> [String] {
        guard today.sleepHours != nil || today.hrv != nil else { return ["No night was measured today, so there is nothing to explain it with."] }
        var down: [String] = [], up: [String] = []

        if let c = Insights.compare(today.hrv, with: history, \.hrv, days: 30), abs(c.share) >= 0.08 {
            let text = "HRV \(Int(c.value.rounded())) ms, usually \(Int(c.average.rounded()))"
            if c.share < 0 { down.append(text) } else { up.append(text) }
        }
        if let c = Insights.compare(today.restingHeartRate, with: history, \.restingHeartRate, days: 30), abs(c.difference) >= 3 {
            let text = "resting heart rate \(Int(c.value.rounded())), usually \(Int(c.average.rounded()))"
            if c.difference > 0 { down.append(text) } else { up.append(text) }
        }
        if let slept = today.sleepHours, let need = today.sleepNeedHours {
            let text = "slept \(Insights.duration(slept)) of the \(Insights.duration(need)) needed"
            if need - slept >= 0.75 { down.append(text) } else if slept >= need { up.append(text) }
        }
        if let debt = Insights.sleepDebt([today] + history), debt >= 3 { down.append("\(Insights.duration(debt)) short on sleep this week") }
        if let c = Insights.compare(today.skinTemperature, with: history, \.skinTemperature, days: 30), c.difference >= 0.6 {
            down.append("skin \(Format.oneDecimal(c.difference)) °C warmer than usual")
        }
        if let c = Insights.compare(today.respiratoryRate, with: history, \.respiratoryRate, days: 30), c.difference >= 1 {
            down.append("breathing \(Format.oneDecimal(c.value)) a minute, usually \(Format.oneDecimal(c.average))")
        }
        let before = history.first { $0.day == today.day.adding(days: -1, calendar: calendar) }
        if let strain = before?.dayStrain {
            let limit = Insights.strainTarget(recovery: before?.recovery, shift: StrainCapacity.shift(history))?.upperBound ?? 14
            if strain > limit { down.append("yesterday was heavy, strain \(Format.oneDecimal(strain))") }
            if strain < 8 { up.append("yesterday was light, strain \(Format.oneDecimal(strain))") }
        }
        if let asleep = today.activities.filter({ $0.kind == .sleep }).max(by: { $0.durationMinutes < $1.durationMinutes })?.start,
           let last = (before?.activities ?? []).filter({ !$0.kind.isRest && $0.end <= asleep }).max(by: { $0.end < $1.end }) {
            let gap = asleep.timeIntervalSince(last.end) / 3600
            if gap < 3 { down.append("\(last.kind.title.lowercased()) ended \(Insights.duration(gap)) before you fell asleep") }
        }

        var lines: [String] = []
        if let recovery = today.recovery { lines.append("Recovery today: \(Format.percent(recovery)).") }
        if !down.isEmpty { lines.append("Can pull recovery down: \(down.joined(separator: "; ")).") }
        if !up.isEmpty { lines.append("Helps recovery: \(up.joined(separator: "; ")).") }
        if down.isEmpty && up.isEmpty { lines.append("Nothing stands out: the night and yesterday were close to normal.") }
        return lines + ["These are likely reasons, not proof."]
    }

    // MARK: After a workout

    public struct Review: Equatable, Sendable {
        public var lines: [String]
        /// One thing to do.
        public var tip: String
    }

    /// What a workout did, against your own earlier ones and that day's target. nil without heart rate, sleep or rest.
    /// - Parameter next: the day after, once it's there: how you recovered from it.
    public static func review(_ activity: ActivitySummary, day: DaySummary, earlier: [DaySummary], next: DaySummary?, isToday: Bool) -> Review? {
        guard !activity.kind.isRest, activity.averageHeartRate > 0, activity.strain > 0 else { return nil }
        let name = activity.kind.title.lowercased()
        let word: String
        switch activity.strain {
        case ..<6: word = "light"
        case ..<10: word = "moderate"
        case ..<14: word = "hard"
        default: word = "very hard"
        }
        var lines = ["Strain \(Format.oneDecimal(activity.strain)): \(word) for your heart."]

        let same = earlier.flatMap(\.activities).filter { $0.kind == activity.kind && $0.strain > 0 }
        if activity.kind != .activity, same.count >= 3, let usual = Statistics.mean(same.map(\.strain)) {
            let difference = activity.strain - usual
            lines.append(abs(difference) < 1 ? "About as hard as your usual \(name)."
                : "\(difference > 0 ? "Harder" : "Easier") than your usual \(name), which is around \(Format.oneDecimal(usual)).")
        }

        var tip = isToday ? "Drink enough and eat something with protein." : "Compare it with your next \(name) to see if it gets easier."
        if let strain = day.dayStrain, let target = Insights.strainTarget(recovery: day.recovery, shift: StrainCapacity.shift(earlier)) {
            let range = "\(Int(target.lowerBound))–\(Int(target.upperBound))"
            let start = isToday ? "Your day is now at" : "The day ended at"
            if strain > target.upperBound {
                lines.append("\(start) \(Format.oneDecimal(strain)), over the target of \(range).")
                if isToday { tip = "Keep the rest of the day easy and go to bed on time." }
            } else if strain >= target.lowerBound {
                lines.append("\(start) \(Format.oneDecimal(strain)), inside the target of \(range).")
                if isToday { tip = "That's enough for today. Recover well." }
            } else {
                lines.append("\(start) \(Format.oneDecimal(strain)), under the target of \(range).")
                if isToday { tip = "There's room for a bit more today, if you feel good." }
            }
        }
        if !isToday, let recovery = next?.recovery {
            lines.append("The next morning your recovery was \(Format.percent(recovery)).")
            if recovery < 34 { tip = "Your body needed more rest after this day. Plan an easy day after one like it." }
            if recovery >= 67 { tip = "You recovered well from this day, so you can handle one like it." }
        }
        return Review(lines: lines, tip: tip)
    }
}
