import Foundation

/// Your numbers against your own normal, and what they mean for today.
/// Everything here is plain arithmetic on recent days, so it's instant and works offline.
public enum Insights {
    // MARK: Baselines

    /// How today compares with your recent average.
    public struct Comparison: Equatable, Sendable {
        public var value: Double
        public var average: Double
        /// value − average
        public var difference: Double { value - average }
        /// Difference as a share of the average, e.g. 0.12 for 12% above.
        public var share: Double { average == 0 ? 0 : difference / average }
    }

    public static func compare(_ value: Double?, with history: [DaySummary], _ metric: KeyPath<DaySummary, Double?>, days: Int) -> Comparison? {
        guard let value else { return nil }
        let earlier = history.sorted { $0.day > $1.day }.prefix(days).compactMap { $0[keyPath: metric] }
        guard earlier.count >= 3, let average = Statistics.mean(earlier) else { return nil }
        return Comparison(value: value, average: average)
    }

    // MARK: Strain target

    /// How hard to go today, on the 0–21 strain scale, from this morning's recovery.
    public static func strainTarget(recovery: Double?) -> ClosedRange<Double>? {
        guard let recovery else { return nil }
        switch RecoveryZone(score: recovery) {
        case .green: return 14...18
        case .yellow: return 10...14
        case .red: return 5...10
        }
    }

    // MARK: Sleep

    /// Hours you slept less than you needed over the last week (nights with data only).
    public static func sleepDebt(_ days: [DaySummary], nights: Int = 7) -> Double? {
        let recent = days.sorted { $0.day > $1.day }.prefix(nights)
        let gaps = recent.compactMap { day -> Double? in
            guard let slept = day.sleepHours, let need = day.sleepNeedHours else { return nil }
            return max(0, need - slept)
        }
        guard !gaps.isEmpty else { return nil }
        return (gaps.reduce(0, +) * 10).rounded() / 10
    }

    /// How regular your bed and wake times were over the last four nights, 0–100.
    /// 100 is the same times every night; an hour of spread on both loses about 50 points.
    public static func sleepConsistency(_ days: [DaySummary], calendar: Calendar, nights: Int = 4) -> Double? {
        let details = days.sorted { $0.day > $1.day }.prefix(nights).compactMap(\.sleep)
        guard details.count >= 3 else { return nil }
        func minutesFromNoon(_ date: Date) -> Double {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            // Count from noon so 23:30 and 00:30 are close, not 23 hours apart.
            return Double(((parts.hour ?? 0) + 12) % 24 * 60 + (parts.minute ?? 0))
        }
        guard let bedSpread = Statistics.standardDeviation(details.map { minutesFromNoon($0.bedtime) }),
              let wakeSpread = Statistics.standardDeviation(details.map { minutesFromNoon($0.wakeTime) }) else { return nil }
        let spread = (bedSpread + wakeSpread) / 2
        return Statistics.clamp(100 - spread * 50 / 60, 0, 100).rounded()
    }

    // MARK: The daily notes

    public struct Note: Equatable, Sendable {
        public enum Kind: Sendable { case morning, evening }
        public var kind: Kind
        public var title: String
        /// Two or three short facts, each against your normal.
        public var lines: [String]
        /// One thing to do.
        public var tip: String
    }

    /// The morning note: how ready you are, and how hard to go today.
    public static func morning(today: DaySummary, history: [DaySummary], memory: UserMemory, calendar: Calendar) -> Note? {
        guard today.recovery != nil || today.sleepHours != nil else { return nil }
        var lines: [String] = []

        if let recovery = today.recovery {
            var line = "Recovery \(Int(recovery))%"
            if let c = compare(recovery, with: history, \.recovery, days: 7) {
                line += c.difference >= 3 ? ", above your 7-day average of \(Int(c.average))%." :
                        c.difference <= -3 ? ", below your 7-day average of \(Int(c.average))%." : ", about your usual."
            } else {
                line += "."
            }
            lines.append(line)
        }
        if let slept = today.sleepHours {
            var line = "Slept \(Format.hoursMinutes(slept))"
            if let need = today.sleepNeedHours { line += " of the \(Format.hoursMinutes(need)) you needed" }
            if let sleep = today.sleep, sleep.disturbances >= 6 { line += ", with \(sleep.disturbances) wake-ups" }
            lines.append(line + ".")
        }
        if let c = compare(today.hrv, with: history, \.hrv, days: 30), abs(c.share) >= 0.08 {
            lines.append("HRV \(Int(c.value)) ms, \(c.share > 0 ? "higher" : "lower") than your usual \(Int(c.average)).")
        } else if let c = compare(today.restingHeartRate, with: history, \.restingHeartRate, days: 30), abs(c.difference) >= 3 {
            lines.append("Resting heart rate \(Int(c.value)), \(c.difference > 0 ? "up" : "down") from your usual \(Int(c.average)).")
        }

        let tip = morningTip(today: today, history: history, memory: memory, calendar: calendar)
        return Note(kind: .morning, title: "Morning brief", lines: Array(lines.prefix(3)), tip: tip)
    }

    static func morningTip(today: DaySummary, history: [DaySummary], memory: UserMemory, calendar: Calendar) -> String {
        let debt = sleepDebt([today] + history) ?? 0
        let usual = favouriteSport(history)
        let sport = usual.map { " like \($0.title.lowercased())" } ?? ""
        guard let recovery = today.recovery, let target = strainTarget(recovery: recovery) else {
            return debt >= 2 ? "You're \(duration(debt)) short on sleep this week. An earlier night helps most." :
                "Recovery compares nights, so it starts after your second night with the band."
        }
        let range = "\(Int(target.lowerBound))–\(Int(target.upperBound))"
        if memory.mentionsInjury, recovery < 67 {
            return "Go easy today (strain \(range)) and spare the sore spot you told me about."
        }
        switch RecoveryZone(score: recovery) {
        case .green: return "Good day to push\(sport): aim for strain \(range)."
        case .yellow: return "A steady day: aim for strain \(range). Moderate training\(sport) is fine."
        case .red:
            return debt >= 2 ? "Take it easy (strain \(range)) and get to bed early: you're \(duration(debt)) short this week."
                : "Your body is asking for rest: keep strain around \(range) and stretch or walk instead."
        }
    }

    /// The evening note: how the day went, and when to sleep.
    public static func evening(today: DaySummary, bedtime: String?, history: [DaySummary]) -> Note? {
        var lines: [String] = []
        if let strain = today.dayStrain {
            var line = "Strain \(String(format: "%.1f", strain))"
            if let target = strainTarget(recovery: today.recovery) {
                line += strain < target.lowerBound - 0.5 ? ", under today's target of \(Int(target.lowerBound))–\(Int(target.upperBound))." :
                        strain > target.upperBound + 0.5 ? ", over today's target of \(Int(target.lowerBound))–\(Int(target.upperBound))." :
                        ", right in today's target."
            } else {
                line += "."
            }
            lines.append(line)
        }
        let workouts = today.activities.filter { !$0.kind.isRest }
        if !workouts.isEmpty {
            let names = workouts.map { $0.kind.title.lowercased() }
            lines.append("Logged \(names.joined(separator: ", ")) (\(workouts.reduce(0) { $0 + $1.durationMinutes }) min).")
        }
        if let stress = today.averageStress {
            let usual = Statistics.mean(history.prefix(14).compactMap(\.averageStress))
            if let usual, stress - usual >= 0.3 {
                lines.append("Stress ran higher than usual today.")
            } else if stress < 1 {
                lines.append("A calm day for stress.")
            }
        }
        guard !lines.isEmpty else { return nil }
        let tip = bedtime.map { "Aim to be in bed by \($0) to meet tonight's sleep need." } ?? "Wind down early for a good night."
        return Note(kind: .evening, title: "Evening wrap", lines: Array(lines.prefix(3)), tip: tip)
    }

    /// "2 h 30 min", "45 min".
    public static func duration(_ hours: Double) -> String {
        let minutes = Int((hours * 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }

    /// The sport you log most often lately.
    public static func favouriteSport(_ history: [DaySummary]) -> ActivitySummary.Kind? {
        let kinds = history.prefix(28).flatMap(\.activities).map(\.kind).filter { !$0.isRest && $0 != .activity && $0 != .biking }
        let counts = Dictionary(grouping: kinds, by: { $0 }).mapValues(\.count)
        return counts.max { $0.value < $1.value }.map(\.key)
    }
}
