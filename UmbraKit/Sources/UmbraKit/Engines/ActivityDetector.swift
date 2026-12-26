import Foundation

/// Finds sleep, naps and workouts in heart rate alone, the way WHOOP auto-detects them.
///
/// It works from two patterns:
/// - **Rest:** heart rate settles close to your resting rate and stays there.
///   Long or night-time stretches are sleep; shorter daytime ones are naps.
///   Lying awake in bed (phone, videos) looks the same at first glance, so a rest also has to pass
///   the two checks WHOOP-style trackers lean on (Walch 2019; van Hees 2015):
///   - **Still wrist:** minutes the motion sensor marks as moving never count as rest.
///   - **Real drop:** sleep pulls heart rate below quiet-awake level, so the block needs a stretch
///     (20 min for sleep, 10 for a nap) right near your sleeping resting rate. Awake in bed sits a
///     few beats higher and never gets there.
///   A night with a faster heart than usual never gets there either. There the wrist decides (see `stillNights`).
/// - **Effort:** heart rate stays well above resting (40% of the way to your max) for 12+ minutes.
///
/// Brief wake-ups during sleep and short pauses during a workout are bridged.
public enum ActivityDetector {
    public struct Settings: Equatable, Sendable {
        public var restingHeartRate: Double
        public var maxHeartRate: Double
        public var sex: Sex

        /// Rest: within this many bpm of resting (at least), or 12% of it.
        public var restMarginBpm = 8.0
        /// Effort: this share of the way from resting to max.
        public var effortShare = 0.40
        public var minimumNapMinutes = 30.0
        public var minimumSleepMinutes = 90.0
        /// Rest this long counts as sleep at any time of day.
        public var longSleepMinutes = 180.0
        public var minimumWorkoutMinutes = 12.0
        /// Gaps bridged inside one block.
        public var restGapMinutes = 20.0
        public var effortGapMinutes = 4.0
        /// Two workouts with a rest this long between them are one session (sets in the gym, a break at tennis)…
        public var sessionGapMinutes = 15.0
        /// …as long as the heart stayed up a little: this share of the way from resting to max.
        public var sessionGapShare = 0.20
        /// "Real drop": within this many bpm of resting (at least), or 8% of it.
        public var sleepCoreMarginBpm = 5.0
        public var sleepCoreMinutes = 20.0
        public var napCoreMinutes = 10.0
        /// Light sleep and REM around a sure sleep: up to this far above resting (at least), or 25% of it,
        /// and only with a still wrist.
        public var lightSleepMarginBpm = 14.0
        public var lightSleepGapMinutes = 15.0
        /// How far a sleep can grow. Before it: only a normal drift-off. Someone who can't sleep lies just as
        /// still for hours, at the same heart rate as light sleep, and that must never count as sleep.
        public var maximumGrowthBefore = 10.0
        /// Unless the wrist didn't stir once for this long: nobody lies awake like that. Checked on real nights:
        /// awake in bed never got past 13 minutes, the light start of a night lasted 61.
        public var unbrokenStillMinutes = 30.0
        public var maximumStillBefore = 240.0
        /// After it: light sleep and REM towards the morning.
        public var maximumGrowthAfter = 120.0
        /// Awake this long near the end, with only a short still moment after it, was the real wake-up.
        public var finalWakeMinutes = 10.0
        public var shortTailMinutes = 15.0
        /// Your own usual hours, once known.
        public var habits: SleepHabits?

        public init(restingHeartRate: Double, maxHeartRate: Double, sex: Sex = .male) {
            self.restingHeartRate = restingHeartRate
            self.maxHeartRate = maxHeartRate
            self.sex = sex
        }

        public var restCeiling: Double { restingHeartRate + max(restMarginBpm, restingHeartRate * 0.12) }
        public var lightSleepCeiling: Double { restingHeartRate + max(lightSleepMarginBpm, restingHeartRate * 0.25) }
        public var effortFloor: Double { restingHeartRate + effortShare * (maxHeartRate - restingHeartRate) }
        public var sessionGapFloor: Double { restingHeartRate + sessionGapShare * (maxHeartRate - restingHeartRate) }
        public var sleepCoreCeiling: Double { restingHeartRate + max(sleepCoreMarginBpm, restingHeartRate * 0.08) }
    }

    /// How long after its end a workout can still be waiting for more heart rate.
    static let longestWait: TimeInterval = 3600

    /// True while a found workout can still grow: the heart rate goes no further than its end plus the longest rest
    /// that `joinedSessions` bridges. An hour later it counts as done, also when the band came off.
    public static func isProcessing(_ activity: ActivitySummary, dataUntil: Date?, now: Date) -> Bool {
        guard activity.wasAutoDetected, !activity.kind.isRest, let dataUntil else { return false }
        let gap = Settings(restingHeartRate: 60, maxHeartRate: 190).sessionGapMinutes * 60
        return dataUntil.timeIntervalSince(activity.end) < gap && now.timeIntervalSince(activity.end) < longestWait
    }

    /// Detected activities, oldest first. IDs are stable for the same start minute.
    public static func detect(_ minutes: [MinuteHeartRate], settings: Settings, calendar: Calendar) -> [ActivitySummary] {
        guard minutes.count >= 10 else { return [] }
        let sorted = minutes.sorted { $0.time < $1.time }

        let calm = smoothed(sorted, radiusMinutes: 7)
        // A moving wrist is awake, whatever the heart says (nil = no motion data, trust the heart).
        let restMinutes = calm.filter { $0.bpm <= settings.restCeiling && $0.still != false }
        let found = blocks(restMinutes, maxGapMinutes: settings.restGapMinutes)
            .compactMap { restActivity($0, all: sorted, calm: calm, settings: settings, calendar: calendar) }
        let sure = (found + stillNights(calm, all: sorted, settings: settings, calendar: calendar)).sorted { $0.start < $1.start }
        let whole = grown(sure, all: sorted, calm: calm, settings: settings)
        let rest = whole
            .map { startedWhenStill($0, others: whole, all: sorted, calm: calm, settings: settings) }
            .map { endedAtWakeUp($0, all: sorted, settings: settings) }

        let effortMinutes = smoothed(sorted, radiusMinutes: 2).filter { $0.bpm >= settings.effortFloor }
        let effort = blocks(effortMinutes, maxGapMinutes: settings.effortGapMinutes)
            .compactMap { workout($0, all: sorted, settings: settings) }
            // A spike inside a sleep is not a workout.
            .filter { candidate in !rest.contains { $0.kind == .sleep && $0.mostlyOverlaps(start: candidate.start, end: candidate.end) } }

        return (rest + effort).sorted { $0.start < $1.start }
    }

    /// One session instead of loose pieces: a rest in the gym is longer than the pauses `detect` bridges, so one
    /// workout came out as three. Joins found workouts when the rest between them is short, your heart hadn't
    /// calmed down, and nothing else happened in between (`others`: sleep, or something you logged yourself).
    public static func joinedSessions(_ found: [ActivitySummary], others: [ActivitySummary] = [],
                                      minutes: [MinuteHeartRate], settings: Settings) -> [ActivitySummary] {
        let sorted = minutes.sorted { $0.time < $1.time }
        let rests = found.filter(\.kind.isRest)
        var sessions: [ActivitySummary] = []
        for next in found.filter({ !$0.kind.isRest }).sorted(by: { $0.start < $1.start }) {
            guard let last = sessions.last, last.kind == next.kind, last.wasAutoDetected, next.wasAutoDetected,
                  next.start.timeIntervalSince(last.end) <= settings.sessionGapMinutes * 60,
                  !(rests + others).contains(where: { $0.end > last.end && $0.start < next.start }),
                  let pause = Statistics.mean(sorted.filter { $0.time >= last.end && $0.time < next.start }.map(\.bpm)),
                  pause >= settings.sessionGapFloor else {
                sessions.append(next)
                continue
            }
            sessions[sessions.count - 1] = effort(start: last.start, end: max(last.end, next.end), all: sorted, settings: settings)
        }
        return (rests + sessions).sorted { $0.start < $1.start }
    }

    /// Was your heart already up before a workout "started"? Walks back from its start for as long as it stayed above calm,
    /// a few quiet minutes in between allowed. nil when there's nothing: then the start is right, or a slow warm-up hid it.
    public static func earlierStart(of activity: ActivitySummary, minutes: [MinuteHeartRate], settings: Settings) -> Date? {
        let earliest = activity.start.addingTimeInterval(-45 * 60)
        let before = smoothed(minutes.filter { $0.time >= earliest && $0.time < activity.end }.sorted { $0.time < $1.time }, radiusMinutes: 2)
            .filter { $0.time < activity.start }
        var start = activity.start
        for minute in before.reversed() where minute.bpm >= settings.sessionGapFloor {
            guard start.timeIntervalSince(minute.time) <= 5 * 60 else { break }
            start = minute.time
        }
        return activity.start.timeIntervalSince(start) >= 3 * 60 ? start : nil
    }

    /// Rolling median over ±radius minutes (by time, so gaps are respected).
    static func smoothed(_ minutes: [MinuteHeartRate], radiusMinutes: Double) -> [MinuteHeartRate] {
        let radius = radiusMinutes * 60
        var result: [MinuteHeartRate] = []
        result.reserveCapacity(minutes.count)
        var low = 0
        var high = 0
        for (index, minute) in minutes.enumerated() {
            while minutes[low].time < minute.time.addingTimeInterval(-radius) { low += 1 }
            if high < index { high = index }
            while high + 1 < minutes.count, minutes[high + 1].time <= minute.time.addingTimeInterval(radius) { high += 1 }
            let window = minutes[low...high].map(\.bpm).sorted()
            result.append(MinuteHeartRate(time: minute.time, bpm: window[window.count / 2], still: minute.still))
        }
        return result
    }

    /// Groups minutes into runs, allowing gaps up to `maxGapMinutes` between them.
    static func blocks(_ minutes: [MinuteHeartRate], maxGapMinutes: Double) -> [[MinuteHeartRate]] {
        var result: [[MinuteHeartRate]] = []
        for minute in minutes {
            if let last = result.last?.last, minute.time.timeIntervalSince(last.time) <= maxGapMinutes * 60 + 60 {
                result[result.count - 1].append(minute)
            } else {
                result.append([minute])
            }
        }
        return result
    }

    /// Some nights your heart stays well above its usual level, and the heart rule finds no sleep at all. A wrist that
    /// doesn't stir for half an hour is asleep too: from the first such stretch to the last one is a sure sleep.
    static func stillNights(_ calm: [MinuteHeartRate], all: [MinuteHeartRate], settings: Settings, calendar: Calendar) -> [ActivitySummary] {
        blocks(calm.filter { $0.still == true && $0.bpm <= settings.lightSleepCeiling }, maxGapMinutes: settings.lightSleepGapMinutes)
            .compactMap { block in
                let unbroken = blocks(block, maxGapMinutes: 0).map(span).filter { $0.2 >= settings.unbrokenStillMinutes }
                guard let start = unbroken.first?.0, let end = unbroken.last?.1,
                      isSleepLength(end.timeIntervalSince(start) / 60, from: start, settings: settings, calendar: calendar) else { return nil }
                return summary(.sleep, start: start, end: end, all: all)
            }
    }

    /// Long enough to be sleep and not a nap: at night that takes less.
    private static func isSleepLength(_ minutes: Double, from start: Date, settings: Settings, calendar: Calendar) -> Bool {
        minutes >= settings.longSleepMinutes || (isNight(start, settings: settings, calendar: calendar) && minutes >= settings.minimumSleepMinutes)
    }

    private static func isNight(_ start: Date, settings: Settings, calendar: Calendar) -> Bool {
        let hour = calendar.component(.hour, from: start)
        return hour >= 20 || hour < 6 || settings.habits?.isUsualSleepTime(start, calendar: calendar) == true
    }

    /// The strict rule above only finds the calm heart of a night. Light sleep and REM run 10–15 bpm higher,
    /// so mornings were cut short. Here a sure sleep grows over the minutes next to it where the wrist lies
    /// still and the heart is near sleeping level.
    static func grown(_ rests: [ActivitySummary], all: [MinuteHeartRate], calm: [MinuteHeartRate], settings: Settings) -> [ActivitySummary] {
        guard rests.contains(where: { $0.kind == .sleep }) else { return rests }
        // Needs the motion sensor: on heart rate alone, lying awake looks the same.
        let light = blocks(calm.filter { $0.still == true && $0.bpm <= settings.lightSleepCeiling },
                           maxGapMinutes: settings.lightSleepGapMinutes)
        var result: [ActivitySummary] = []
        for rest in rests {
            var start = rest.start, end = rest.end
            if rest.kind == .sleep {
                for block in light {
                    let (from, to, _) = span(block)
                    guard from <= rest.end, to >= rest.start else { continue }
                    let earliest = max(from, rest.start.addingTimeInterval(-settings.maximumGrowthBefore * 60))
                    let latest = min(to, rest.end.addingTimeInterval(settings.maximumGrowthAfter * 60))
                    if earliest < start, share(of: block, from: earliest, to: start) >= 0.5 { start = earliest }
                    if latest > end, share(of: block, from: end, to: latest) >= 0.5 { end = latest }
                }
            }
            // Two pieces that grew into each other are one sleep.
            if let last = result.last, start < last.end, last.kind == .sleep || rest.kind == .sleep {
                result[result.count - 1] = summary(.sleep, start: min(last.start, start), end: max(last.end, end), all: all)
            } else {
                result.append(start == rest.start && end == rest.end ? rest : summary(rest.kind, start: start, end: end, all: all))
            }
        }
        return result
    }

    /// A night can start with an hour of light sleep, a few beats above the sure part. Lying awake looks the same to
    /// the heart, but not to the wrist: awake it stirs every few minutes, asleep it can lie still for an hour.
    static func startedWhenStill(_ rest: ActivitySummary, others: [ActivitySummary], all: [MinuteHeartRate],
                                 calm: [MinuteHeartRate], settings: Settings) -> ActivitySummary {
        guard rest.kind == .sleep else { return rest }
        let earlierRest = others.filter { $0.end <= rest.start }.map(\.end).max() ?? .distantPast
        let earliest = max(earlierRest, rest.start.addingTimeInterval(-settings.maximumStillBefore * 60))
        let before = calm.filter { $0.time >= earliest && $0.time < rest.start && $0.still == true }
        var start = rest.start
        var edge = rest.start
        for run in blocks(before, maxGapMinutes: 0).reversed() {
            let (from, to, length) = span(run)
            guard edge.timeIntervalSince(to) <= settings.lightSleepGapMinutes * 60 else { break }
            edge = from
            if length >= settings.unbrokenStillMinutes,
               let middle = Statistics.percentile(run.map(\.bpm), 0.5), middle <= settings.lightSleepCeiling { start = from }
        }
        return start == rest.start ? rest : summary(.sleep, start: start, end: rest.end, all: all)
    }

    /// Waking up, turning around for a while and then lying still for a few minutes isn't more sleep. The gap
    /// rule bridged that, so nights ended 20 minutes late. Sleep-lab scoring does the same: a few "asleep"
    /// minutes after a long wake count as awake (Webster 1982). Needs the motion sensor.
    static func endedAtWakeUp(_ rest: ActivitySummary, all: [MinuteHeartRate], settings: Settings) -> ActivitySummary {
        guard rest.kind == .sleep else { return rest }
        let inside = all.filter { $0.time >= rest.start && $0.time < rest.end && $0.still != nil }
        var end = rest.end
        var last = inside.count - 1
        while true {
            while last >= 0, inside[last].still == true { last -= 1 }
            guard last >= 0 else { break }
            var first = last
            while first > 0, inside[first - 1].still == false { first -= 1 }
            let wakeUp = inside[first].time
            let backUp = inside[last].time.addingTimeInterval(60)
            guard backUp.timeIntervalSince(wakeUp) >= settings.finalWakeMinutes * 60,
                  end.timeIntervalSince(backUp) < settings.shortTailMinutes * 60,
                  wakeUp.timeIntervalSince(rest.start) >= settings.minimumSleepMinutes * 60 else { break }
            end = wakeUp
            last = first - 1
        }
        return end == rest.end ? rest : summary(.sleep, start: rest.start, end: end, all: all)
    }

    /// Share of the minutes between two times that are in the block.
    private static func share(of block: [MinuteHeartRate], from start: Date, to end: Date) -> Double {
        let length = end.timeIntervalSince(start) / 60
        return length > 0 ? Double(block.filter { $0.time >= start && $0.time < end }.count) / length : 0
    }

    private static func summary(_ kind: ActivitySummary.Kind, start: Date, end: Date, all: [MinuteHeartRate]) -> ActivitySummary {
        let inside = all.filter { $0.time >= start && $0.time < end }.map(\.bpm)
        return ActivitySummary(
            id: "auto-\(kind.rawValue)-\(Int(start.timeIntervalSinceReferenceDate / 60))",
            kind: kind, start: start, end: end, strain: 0,
            averageHeartRate: Int((Statistics.mean(inside) ?? 0).rounded()),
            maxHeartRate: Int(inside.max() ?? 0),
            calories: 0, wasAutoDetected: true
        )
    }

    private static func span(_ block: [MinuteHeartRate]) -> (Date, Date, Double) {
        let start = block.first!.time
        let end = block.last!.time.addingTimeInterval(60)
        return (start, end, end.timeIntervalSince(start) / 60)
    }

    /// Longest run of minutes (gaps up to 2 min allowed) at or below `ceiling`, in minutes.
    static func longestRun(_ minutes: [MinuteHeartRate], atOrBelow ceiling: Double) -> Double {
        var best = 0.0
        var runStart: Date?
        var last: Date?
        for minute in minutes {
            let low = minute.bpm <= ceiling && minute.still != false
            if low, let previous = last, let start = runStart, minute.time.timeIntervalSince(previous) <= 180 {
                last = minute.time
                best = max(best, minute.time.timeIntervalSince(start) / 60 + 1)
            } else if low {
                runStart = minute.time
                last = minute.time
                best = max(best, 1)
            } else {
                runStart = nil
                last = nil
            }
        }
        return best
    }

    private static func restActivity(_ block: [MinuteHeartRate], all: [MinuteHeartRate], calm: [MinuteHeartRate], settings: Settings, calendar: Calendar) -> ActivitySummary? {
        let (start, end, length) = span(block)
        guard length >= settings.minimumNapMinutes, Double(block.count) / length >= 0.6 else { return nil }
        let kind: ActivitySummary.Kind
        if isSleepLength(length, from: start, settings: settings, calendar: calendar) {
            kind = .sleep
        } else if !isNight(start, settings: settings, calendar: calendar), length <= settings.longSleepMinutes {
            kind = .nap
        } else {
            return nil
        }
        // Real drop: lying awake stays a few beats above sleeping level, sleep gets down to it.
        let core = longestRun(calm.filter { $0.time >= start && $0.time < end }, atOrBelow: settings.sleepCoreCeiling)
        guard core >= (kind == .sleep ? settings.sleepCoreMinutes : settings.napCoreMinutes) else { return nil }
        return summary(kind, start: start, end: end, all: all)
    }

    private static func workout(_ block: [MinuteHeartRate], all: [MinuteHeartRate], settings: Settings) -> ActivitySummary? {
        let (start, end, length) = span(block)
        guard length >= settings.minimumWorkoutMinutes, Double(block.count) / length >= 0.6 else { return nil }
        return effort(start: start, end: end, all: all, settings: settings)
    }

    /// The numbers of a workout between two times, rests included.
    private static func effort(start: Date, end: Date, all: [MinuteHeartRate], settings: Settings) -> ActivitySummary {
        let inside = all.filter { $0.time >= start && $0.time < end }.map(\.bpm)
        let load = Strain.load(heartRates: inside, sampleMinutes: 1, restingHeartRate: settings.restingHeartRate,
                               maxHeartRate: settings.maxHeartRate, sex: settings.sex)
        return ActivitySummary(
            id: "auto-activity-\(Int(start.timeIntervalSinceReferenceDate / 60))",
            kind: .activity, start: start, end: end,
            strain: (Strain.score(load: load) * 10).rounded() / 10,
            averageHeartRate: Int((Statistics.mean(inside) ?? 0).rounded()),
            maxHeartRate: Int((inside.max() ?? 0).rounded()),
            calories: 0, wasAutoDetected: true
        )
    }
}

/// Your own edits on top of what was detected.
/// Manual activities always win; a detected activity you deleted or changed stays hidden.
public struct ActivityLog: Equatable, Sendable, Codable {
    public struct Range: Equatable, Sendable, Codable {
        public var start: Date
        public var end: Date
        public init(start: Date, end: Date) {
            self.start = start
            self.end = end
        }
    }

    public var manual: [ActivitySummary]
    /// Time ranges of detected activities you removed or replaced.
    public var dismissed: [Range]

    public init(manual: [ActivitySummary] = [], dismissed: [Range] = []) {
        self.manual = manual
        self.dismissed = dismissed
    }

    /// Detected activities, minus hidden ones and ones your own entries replace, plus your entries.
    public func merged(with detected: [ActivitySummary]) -> [ActivitySummary] {
        (visible(detected) + manual).sorted { $0.start < $1.start }
    }

    /// The same, with pieces of one session joined. Joining comes after hiding: a piece you deleted stays gone,
    /// and your own shorter entry never hides the rest of the session. `naming` gets the joined sessions.
    public func merged(with detected: [ActivitySummary], minutes: [MinuteHeartRate], settings: ActivityDetector.Settings,
                       naming: ([ActivitySummary]) -> [ActivitySummary] = { $0 }) -> [ActivitySummary] {
        let sessions = ActivityDetector.joinedSessions(visible(detected), others: manual, minutes: minutes, settings: settings)
        return (naming(sessions) + manual).sorted { $0.start < $1.start }
    }

    /// Detected activities you didn't remove or replace.
    private func visible(_ detected: [ActivitySummary]) -> [ActivitySummary] {
        detected.filter { auto in
            // A removed piece only hides a detection it covers most of: deleting a wrong 2 h block
            // must not hide the whole 9 h night that later grew around it.
            !dismissed.contains { auto.isMostlyCovered(by: $0.start, end: $0.end) }
                && !manual.contains { $0.kind.isRest == auto.kind.isRest && auto.mostlyOverlaps(start: $0.start, end: $0.end) }
        }
    }

    public mutating func add(_ activity: ActivitySummary) {
        manual.append(activity)
    }

    /// Replaces an activity with an edited copy. An edited detection becomes your own entry.
    public mutating func update(_ original: ActivitySummary, to edited: ActivitySummary) {
        var copy = edited
        if original.wasAutoDetected {
            dismissed.append(Range(start: original.start, end: original.end))
            copy.wasAutoDetected = false
            copy.id = "manual-" + original.id
        }
        manual.removeAll { $0.id == original.id }
        manual.append(copy)
    }

    public mutating func remove(_ activity: ActivitySummary) {
        if activity.wasAutoDetected {
            dismissed.append(Range(start: activity.start, end: activity.end))
        } else {
            manual.removeAll { $0.id == activity.id }
        }
    }

    /// Puts one activity in the place of several.
    public mutating func combine(_ parts: [ActivitySummary], into whole: ActivitySummary) {
        for part in parts { remove(part) }
        add(whole)
    }

    /// The same activities at the same times (numbers filled in later don't count).
    public func hasSameEntries(as other: ActivityLog) -> Bool {
        func lines(_ log: ActivityLog) -> [String] {
            log.manual.map { "\($0.id) \($0.kind.rawValue) \($0.start.timeIntervalSince1970) \($0.end.timeIntervalSince1970) \(($0.focus ?? []).map(\.rawValue))" }
        }
        return lines(self) == lines(other) && dismissed == other.dismissed
    }
}

/// Turns clock times like "23:30 to 7:15" into real dates, looking back from now.
public enum ActivityTimeResolver {
    /// The end is the most recent time that clock time happened (up to 10 minutes ahead, for "until now");
    /// the start is the most recent time before that.
    public static func resolve(startHour: Int, startMinute: Int, endHour: Int, endMinute: Int, now: Date, calendar: Calendar) -> (start: Date, end: Date)? {
        guard let end = latest(hour: endHour, minute: endMinute, notAfter: now.addingTimeInterval(600), calendar: calendar),
              let start = latest(hour: startHour, minute: startMinute, notAfter: end.addingTimeInterval(-60), calendar: calendar) else {
            return nil
        }
        return (start, end)
    }

    static func latest(hour: Int, minute: Int, notAfter limit: Date, calendar: Calendar) -> Date? {
        guard let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: limit) else { return nil }
        if today <= limit { return today }
        return calendar.date(byAdding: .day, value: -1, to: today)
    }
}
