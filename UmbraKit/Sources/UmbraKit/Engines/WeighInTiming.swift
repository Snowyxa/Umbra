import Foundation

/// When to step on the scale so the number means something: in the morning, after the toilet, before eating or drinking.
/// Later in the day food and water easily add 1–2 kg, so a morning number and an evening number can't be compared.
public enum WeighInTiming {
    public enum Moment: Equatable, Sendable {
        /// Now is the best time.
        case now
        /// Already done today.
        case done
        /// Too late today for a number you can compare.
        case tomorrow
    }

    public static func moment(now: Date, wokeAt: Date?, lastWeighIn: Date?, calendar: Calendar) -> Moment {
        if let lastWeighIn, calendar.isDate(lastWeighIn, inSameDayAs: now) { return .done }
        return isGood(now, wokeAt: wokeAt, calendar: calendar) ? .now : .tomorrow
    }

    /// Within an hour and a half of waking up. Without a known wake time: between 5 and 10 in the morning.
    public static func isGood(_ date: Date, wokeAt: Date?, calendar: Calendar) -> Bool {
        if let wokeAt, calendar.isDate(wokeAt, inSameDayAs: date) { return date >= wokeAt && date.timeIntervalSince(wokeAt) <= 90 * 60 }
        return (5..<10).contains(calendar.component(.hour, from: date))
    }

    public static func text(_ moment: Moment) -> String {
        switch moment {
        case .now: return "Good moment now: after the toilet, before you eat or drink."
        case .done: return "Weighed today. Two or three mornings a week is enough."
        case .tomorrow: return "Best tomorrow morning: after the toilet, before you eat or drink."
        }
    }
}
