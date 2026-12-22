import Foundation

/// When you usually sleep, learned from your own nights (with your corrections in them).
///
/// Fixed rules call anything after 6 in the morning a nap. That's wrong for someone who sleeps from
/// 4 to 12, so after a few nights the detector uses your hours instead.
public struct SleepHabits: Equatable, Sendable {
    public static let minimumNights = 4
    public static let nightsUsed = 21
    /// Clock times are counted from 18:00, so a night never runs over the edge.
    static let zeroHour = 18 * 60

    /// Usual bedtime and wake time, in minutes after 18:00.
    public var bed: Int
    public var wake: Int

    public init(bed: Int, wake: Int) {
        self.bed = bed
        self.wake = wake
    }

    /// The middle of your last nights. nil until there are enough. `history`: newest first.
    public static func learn(_ history: [DaySummary], calendar: Calendar) -> SleepHabits? {
        let nights = history.filter { !$0.isDemo }.compactMap(\.sleep).filter { $0.inBedMinutes >= 180 }.prefix(nightsUsed)
        guard nights.count >= minimumNights,
              let bed = Statistics.percentile(nights.map { Double(minutes($0.bedtime, calendar)) }, 0.5),
              let wake = Statistics.percentile(nights.map { Double(minutes($0.wakeTime, calendar)) }, 0.5), wake > bed else { return nil }
        return SleepHabits(bed: Int(bed), wake: Int(wake))
    }

    static func minutes(_ time: Date, _ calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return ((parts.hour ?? 0) * 60 + (parts.minute ?? 0) - zeroHour + 1440) % 1440
    }

    /// From two hours before your usual bedtime until an hour before you usually wake up.
    public func isUsualSleepTime(_ time: Date, calendar: Calendar) -> Bool {
        let minute = Self.minutes(time, calendar)
        return minute >= bed - 120 && minute <= wake - 60
    }

    /// Two hours before your usual bedtime, on the night `time` belongs to.
    /// nil when that night already started earlier than that.
    public func earliestBedtime(for time: Date, calendar: Calendar) -> Date? {
        let ahead = Self.minutes(time, calendar) - (bed - 120)
        return ahead > 0 ? time.addingTimeInterval(Double(-ahead * 60)) : nil
    }
}
