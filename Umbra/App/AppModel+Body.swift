import Foundation
import UmbraKit

/// Weight over time next to training and food, and the one-day file for checking the numbers.
extension AppModel {
    /// Minutes trained that day: from the band's activities, or from the Training tab when that's more.
    func trainingMinutes(on day: DayKey) -> Int {
        let measured = summary(for: day)?.activities.filter { !$0.kind.isRest }.reduce(0) { $0 + $1.durationMinutes } ?? 0
        let logged = trainingLog.entries(on: day, calendar: calendar).filter { !$0.isStretch }.reduce(0) { $0 + $1.minutes }
        return max(measured, logged)
    }

    /// The last 8 weeks: training, meals and weight side by side.
    var bodyWeeks: [BodyTrend.Week] {
        var mealsByDay: [DayKey: Int] = [:]
        for meal in kitchen.meals { mealsByDay[DayKey(meal.eatenAt, calendar: calendar), default: 0] += 1 }
        return BodyTrend.weeks(weighIns, today: today, count: 8, calendar: calendar,
                               trainingMinutes: { trainingMinutes(on: $0) }, meals: { mealsByDay[$0] ?? 0 })
    }

    /// Kilograms a week over the last 4 weeks (nil until there are enough weigh-ins).
    var weightPerWeek: Double? { BodyTrend.weeklyChange(weighIns, now: Date()) }

    /// Average burn of the last complete days (needs 5), for the estimate of what you eat.
    var usualBurn: Double? {
        let days = history(before: today, days: 28).compactMap(\.calories)
        return days.count >= 5 ? Statistics.mean(days) : nil
    }

    /// One line for the Coach, or nil when there's no trend yet.
    var bodyTrendLine: String? {
        guard let change = weightPerWeek else { return nil }
        var line = String(format: "Weight trend (4 weeks): %+.2f kg a week", change)
        if let muscle = BodyTrend.weeklyChange(weighIns, now: Date(), value: { $0.composition.muscleKg(weightKg: $0.weightKg) }) {
            line += String(format: ", muscle %+.2f kg", muscle)
        }
        if let fat = BodyTrend.weeklyChange(weighIns, now: Date(), value: { $0.composition.fatKg(weightKg: $0.weightKg) }) {
            line += String(format: ", fat %+.2f kg", fat)
        }
        return line
    }

    /// The day on file as one small JSON file, to send to Claude.
    func exportDay(_ day: DayKey) throws -> URL {
        let start = day.startDate(in: calendar)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        readings.flush()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let packet = DayPacket.make(day: day, calendar: calendar, readings: readings.readings(from: start, to: end),
                                    body: body.samples(from: start, to: end), summary: summary(for: day), profile: profile,
                                    appVersion: version, firmware: band.deviceInfo["firmware"])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("umbra-day-\(day).json")
        try packet.encoded().write(to: url, options: .atomic)
        return url
    }
}
