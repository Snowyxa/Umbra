import Foundation

/// The stretch of time a day's strain, activities and heart-rate zones are counted over.
///
/// Like WHOOP, a day runs from one night to the next, not from midnight to midnight. Going to bed at 02:00
/// means everything until 02:00 still belongs to the evening before. Going to bed before midnight, or not
/// sleeping at all, falls back to midnight.
public struct DayWindow: Equatable, Sendable {
    public var day: DayKey
    public var start: Date
    public var end: Date

    /// How far into the next day to look for its night. A late sleeper (04:00–12:00) fits easily.
    public static let hoursIntoNextDay = 18.0

    /// Midnight to midnight.
    public static func clock(_ day: DayKey, calendar: Calendar) -> DayWindow {
        DayWindow(day: day, start: day.startDate(in: calendar), end: day.adding(days: 1, calendar: calendar).startDate(in: calendar))
    }

    /// - Parameters:
    ///   - activities: everything found around the day, including the night after it.
    ///   - isOpen: this is the day on screen and its night hasn't been found yet, so it keeps counting past midnight.
    public static func make(day: DayKey, activities: [ActivitySummary], isOpen: Bool, calendar: Calendar) -> DayWindow {
        var window = clock(day, calendar: calendar)
        let midnight = window.end
        if let night = mainSleep(in: activities, endingOn: day, calendar: calendar) {
            window.start = max(window.start, night.start)
        }
        if let next = mainSleep(in: activities, endingOn: day.adding(days: 1, calendar: calendar), calendar: calendar) {
            window.end = max(midnight, next.start)
        } else if isOpen {
            window.end = midnight.addingTimeInterval(hoursIntoNextDay * 3600)
        }
        return window
    }

    /// The night that ends on this day: the longest sleep that began before noon.
    public static func mainSleep(in activities: [ActivitySummary], endingOn day: DayKey, calendar: Calendar) -> ActivitySummary? {
        let noon = day.startDate(in: calendar).addingTimeInterval(12 * 3600)
        return activities
            .filter { $0.kind == .sleep && $0.start < noon && $0.day(calendar: calendar) == day }
            .max { $0.durationMinutes < $1.durationMinutes }
    }

    public func contains(_ time: Date) -> Bool { time >= start && time < end }

    /// Sleep counts for the day you wake up, everything else for the window it started in.
    public func contains(_ activity: ActivitySummary, calendar: Calendar) -> Bool {
        activity.kind.isRest ? activity.day(calendar: calendar) == day : contains(activity.start)
    }
}

/// Decides when Umbra turns the page to a new day.
///
/// Not at midnight: at that moment there's no night yet, so sleep and recovery would be empty until morning.
/// The day before stays on screen until you've slept and are up.
public enum DayTurn {
    /// Awake this long after a night: you're up.
    public static let awakeMinutes = 15.0
    /// A short sleep may just be the first half of the night, so that takes longer.
    public static let awakeMinutesAfterShortSleep = 90.0
    public static let shortSleepMinutes = 180
    /// With no night found (band off, or not synced), the page turns at noon, or two hours after you usually wake up.
    public static let latestWithoutNight = 12.0
    /// With Umbra open in front of you, you're awake: from this hour on the page turns, night found or not.
    public static let openWithoutNight = 9.0
    /// Never later than this, whatever the band says.
    public static let latestHour = 18.0
    /// Training finished before this hour can still belong to the evening before.
    public static let lateSessionHour = 6

    /// The moment to log a finished session under. After midnight, with the evening before still on screen,
    /// that's the last minute of that evening: otherwise it would look undone until morning.
    public static func logDate(now: Date, today: DayKey, calendar: Calendar) -> Date {
        let clockDay = DayKey(now, calendar: calendar)
        guard today == clockDay.adding(days: -1, calendar: calendar),
              calendar.component(.hour, from: now) < lateSessionHour else { return now }
        return clockDay.startDate(in: calendar).addingTimeInterval(-60)
    }

    /// All sleep that ends on this day, in minutes. A night with a long wake-up in it comes in pieces.
    public static func sleptMinutes(in activities: [ActivitySummary], endingOn day: DayKey, calendar: Calendar) -> Int {
        activities.filter { $0.kind == .sleep && $0.day(calendar: calendar) == day }.reduce(0) { $0 + $1.durationMinutes }
    }

    /// The day to show as "today".
    /// - Parameters:
    ///   - night: the sleep that ends today by the clock, if one was found (it may still be going on).
    ///   - lastReading: the newest heart rate after that sleep began. Shows whether you're really up, or
    ///     whether the band just hasn't sent the rest of the night yet.
    ///   - isOpen: Umbra is on screen, so you're awake. Lying still in bed looks like sleep to the band, and
    ///     that used to keep yesterday on screen for up to two hours.
    ///   - sleptMinutes: all sleep that ends today (see `sleptMinutes(in:endingOn:calendar:)`).
    ///   - previousHasData: with nothing recorded yesterday there's nothing to keep on screen.
    public static func today(now: Date, night: ActivitySummary?, lastReading: Date?, previousHasData: Bool,
                             habits: SleepHabits?, isOpen: Bool = false, sleptMinutes: Int = 0, calendar: Calendar) -> DayKey {
        let clockDay = DayKey(now, calendar: calendar)
        guard previousHasData else { return clockDay }
        let yesterday = clockDay.adding(days: -1, calendar: calendar)
        // By the clock: on the days summer time starts or ends, the time since midnight is an hour off.
        let clock = calendar.dateComponents([.hour, .minute, .second], from: now)
        let hour = Double(clock.hour ?? 0), minute = Double(clock.minute ?? 0), second = Double(clock.second ?? 0)
        let hours: Double = hour + minute / 60 + second / 3600
        if hours >= latestHour { return clockDay }

        if isOpen {
            // The rest of the night still fills in when you fall asleep again, or when the band sends more.
            if max(sleptMinutes, night?.durationMinutes ?? 0) >= shortSleepMinutes { return clockDay }
            if hours >= openWithoutNight { return clockDay }
        }

        if let night, night.end <= now {
            // You typed it in yourself, so you're up.
            if !night.wasAutoDetected { return clockDay }
            let needed = night.durationMinutes >= shortSleepMinutes ? awakeMinutes : awakeMinutesAfterShortSleep
            let awake = (lastReading ?? night.end).timeIntervalSince(night.end) / 60
            if awake >= needed { return clockDay }
            // Still asleep: heart rate is coming in, and the sleep runs right up to it.
            let isLive = lastReading.map { now.timeIntervalSince($0) < 30 * 60 } ?? false
            if isLive && awake < awakeMinutes { return yesterday }
        }

        // `wake` counts from 18:00 the evening before.
        let usualWake = habits.map { Double($0.wake) / 60 - 6 } ?? 0
        return hours >= max(latestWithoutNight, usualWake + 2) ? clockDay : yesterday
    }
}
