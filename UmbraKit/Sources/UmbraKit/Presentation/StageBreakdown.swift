import Foundation

/// One line of a "time in each part" table: a name, how long, and its share of the whole.
public struct TimeShare: Equatable, Sendable, Identifiable {
    /// "Awake", "Light", "SWS (Deep)", "REM" — or "Low", "Medium", "High" for stress.
    public var title: String
    public var minutes: Int
    /// 0–100. The shares in one table always add up to 100.
    public var percent: Int
    public var id: String { title }

    public init(title: String, minutes: Int, percent: Int) {
        self.title = title
        self.minutes = minutes
        self.percent = percent
    }

    /// Whole percents that add up to exactly 100 (largest remainder), so the table never says 99% or 101%.
    public static func percents(_ minutes: [Int]) -> [Int] {
        let total = minutes.reduce(0, +)
        guard total > 0 else { return minutes.map { _ in 0 } }
        let exact = minutes.map { Double($0) * 100 / Double(total) }
        var whole = exact.map { Int($0.rounded(.down)) }
        let left = 100 - whole.reduce(0, +)
        let order = exact.indices.sorted { a, b in
            let ra = exact[a] - Double(whole[a]), rb = exact[b] - Double(whole[b])
            return ra != rb ? ra > rb : a < b
        }
        for index in order.prefix(left) { whole[index] += 1 }
        return whole
    }

    static func table(_ parts: [(String, Int)]) -> [TimeShare] {
        let shares = percents(parts.map(\.1))
        return zip(parts, shares).map { TimeShare(title: $0.0, minutes: $0.1, percent: $1) }
    }
}

/// WHOOP's sleep table: Awake, Light, SWS (Deep) and REM, with time and share of time in bed.
public enum SleepStageBreakdown {
    /// nil when the night has no stages (too short or too patchy).
    public static func make(_ sleep: SleepDetail) -> [TimeShare]? {
        guard let light = sleep.lightMinutes, let deep = sleep.deepMinutes, let rem = sleep.remMinutes else { return nil }
        let awake = sleep.latencyMinutes + sleep.awakeMinutes
        guard awake + light + deep + rem > 0 else { return nil }
        return TimeShare.table([("Awake", awake), ("Light", light), ("SWS (Deep)", deep), ("REM", rem)])
    }

    /// Restorative sleep: deep plus REM, the part WHOOP calls out separately.
    public static func restorativeMinutes(_ sleep: SleepDetail) -> Int? {
        guard let deep = sleep.deepMinutes, let rem = sleep.remMinutes else { return nil }
        return deep + rem
    }
}

/// Time spent in low (0–1), medium (1–2) and high (2–3) stress. Each stress reading covers 15 minutes.
public enum StressBreakdown {
    public static let minutesPerPoint = 15

    public static func make(_ points: [StressPoint]) -> [TimeShare]? {
        guard !points.isEmpty else { return nil }
        func minutes(_ level: StressMonitor.Level) -> Int {
            points.filter { StressMonitor.level(for: $0.value) == level }.count * minutesPerPoint
        }
        return TimeShare.table([("Low", minutes(.low)), ("Medium", minutes(.medium)), ("High", minutes(.high))])
    }
}
