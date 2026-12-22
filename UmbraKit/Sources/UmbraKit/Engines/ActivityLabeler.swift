import Foundation

/// Gives detected workouts a sport name, learned from the ones you labelled yourself.
///
/// WHOOP describes its labeller as matching a session against your own history, the time of day,
/// the day of the week and your personal heart rate response, and falling back to a plain
/// "Activity" when it isn't sure. This does the same with a small nearest-neighbour vote:
///
/// - Every activity you logged or relabelled (tennis, gym, …) is an example.
/// - How the wrist moves counts too: a racket, handlebars and a barbell each have their own level, so
///   once two sessions both have motion, that weighs more than the clock.
/// - A new detection gets a vote from each example that looks like it: same kind of hour,
///   same weekday, similar length, similar heart rate (as a share of your heart rate reserve).
/// - Your week plan adds one vote: tennis planned today counts like one matching example.
/// - One "unknown" vote is always in the pot, so one example or the plan alone is never enough;
///   two close examples, or one plus the plan, are.
///
/// So after you correct two or three Saturday tennis sessions, the next one is named for you.
public enum ActivityLabeler {
    public struct Features: Equatable, Sendable {
        /// 1 = Monday … 7 = Sunday.
        public var weekday: Int
        /// Hour of the middle of the session, 0–24.
        public var hour: Double
        public var minutes: Double
        /// Average and max heart rate as a share of reserve (0 = resting, 1 = max).
        public var averageShare: Double
        public var maxShare: Double
        /// Average wrist movement in g, when the band sent it.
        public var motion: Double?
    }

    public struct Settings: Equatable, Sendable {
        public var restingHeartRate: Double
        public var maxHeartRate: Double
        /// Share of all votes the winner needs.
        public var minimumConfidence = 0.6
        /// Always-present "don't know" weight.
        public var unknownWeight = 1.0
        /// Vote from the week plan.
        public var planWeight = 1.0
        /// Only your latest examples count, so habits can change.
        public var maximumExamples = 60

        public init(restingHeartRate: Double, maxHeartRate: Double) {
            self.restingHeartRate = restingHeartRate
            self.maxHeartRate = maxHeartRate
        }
    }

    /// Kinds worth learning: real sports, not sleep or the generic fallback.
    public static func isSport(_ kind: ActivitySummary.Kind) -> Bool {
        !kind.isRest && kind != .activity
    }

    public static func features(of activity: ActivitySummary, settings: Settings, calendar: Calendar) -> Features {
        let middle = activity.start.addingTimeInterval(activity.end.timeIntervalSince(activity.start) / 2)
        let parts = calendar.dateComponents([.hour, .minute], from: middle)
        let range = max(1, settings.maxHeartRate - settings.restingHeartRate)
        func share(_ bpm: Int) -> Double { Statistics.clamp((Double(bpm) - settings.restingHeartRate) / range, 0, 1.2) }
        return Features(
            weekday: WeekPlan.weekday(of: middle, calendar: calendar),
            hour: Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60,
            minutes: max(1, activity.end.timeIntervalSince(activity.start) / 60),
            averageShare: share(activity.averageHeartRate),
            maxShare: share(activity.maxHeartRate),
            motion: activity.averageMotion
        )
    }

    /// Average wrist movement between two times, in g. nil when less than half of it was recorded.
    public static func motion(from start: Date, to end: Date, body: [BodySample]) -> Double? {
        let inside = body.filter { $0.time >= start && $0.time < end }
        guard Double(inside.count) >= end.timeIntervalSince(start) / 2 else { return nil }
        return Statistics.mean(inside.map(\.motion)).map { ($0 * 1000).rounded() / 1000 }
    }

    /// How alike two sessions are, 0–1.
    public static func similarity(_ a: Features, _ b: Features) -> Double {
        // Movement says what you did; the clock only says when. With movement known, tennis on another
        // day or hour is still tennis.
        var motionGap = 0.0
        var knowsMotion = false
        if let first = a.motion, let second = b.motion, first > 0, second > 0 {
            motionGap = log(first / second) / 0.3
            knowsMotion = true
        }
        let hourGap = min(abs(a.hour - b.hour), 24 - abs(a.hour - b.hour)) / (knowsMotion ? 10 : 2.5)
        let lengthGap = log(a.minutes / b.minutes) / 0.45
        let averageGap = (a.averageShare - b.averageShare) / 0.12
        let maxGap = (a.maxShare - b.maxShare) / 0.15
        let distance = hourGap * hourGap + lengthGap * lengthGap + averageGap * averageGap + maxGap * maxGap
            + motionGap * motionGap
        let sameDay = a.weekday == b.weekday ? 1.0 : (knowsMotion ? 0.85 : 0.6)
        return exp(-distance / 2) * sameDay
    }

    /// The best guess and how sure it is (0–1), or nil when nothing votes.
    public static func guess(for activity: ActivitySummary, examples: [ActivitySummary], plan: WeekPlan,
                             settings: Settings, calendar: Calendar) -> (kind: ActivitySummary.Kind, confidence: Double)? {
        let target = features(of: activity, settings: settings, calendar: calendar)
        var votes: [ActivitySummary.Kind: Double] = [:]

        let recent = examples
            .filter { isSport($0.kind) && $0.end <= activity.start }
            .sorted { $0.start > $1.start }
            .prefix(settings.maximumExamples)
        for example in recent {
            votes[example.kind, default: 0] += similarity(target, features(of: example, settings: settings, calendar: calendar))
        }

        // The plan only counts when the length fits (a 20-minute walk isn't your 60-minute gym session).
        for session in plan.sessions(on: target.weekday) {
            guard let kind = session.kind.activityKind, isSport(kind), session.minutes > 0 else { continue }
            let ratio = target.minutes / Double(session.minutes)
            if ratio >= 0.4 && ratio <= 2.0 {
                votes[kind, default: 0] += settings.planWeight
            }
        }

        guard let best = votes.max(by: { $0.value < $1.value }), best.value > 0 else { return nil }
        let total = votes.values.reduce(0, +) + settings.unknownWeight
        return (best.key, best.value / total)
    }

    /// Names generic detected workouts when sure enough; everything else is left alone.
    public static func label(_ detected: [ActivitySummary], examples: [ActivitySummary], plan: WeekPlan,
                             settings: Settings, calendar: Calendar) -> [ActivitySummary] {
        detected.map { activity in
            guard activity.wasAutoDetected, activity.kind == .activity,
                  let guess = guess(for: activity, examples: examples, plan: plan, settings: settings, calendar: calendar),
                  guess.confidence >= settings.minimumConfidence else {
                return activity
            }
            var named = activity
            named.kind = guess.kind
            return named
        }
    }
}
