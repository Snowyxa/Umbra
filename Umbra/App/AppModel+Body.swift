import Foundation
import UIKit
import UmbraKit

/// Weight over time next to training and food, and the one-day file for checking the numbers.
extension AppModel {
    /// Minutes trained that day: from the band's activities, or from the Training tab when that's more.
    func trainingMinutes(on day: DayKey) -> Int {
        let measured = summary(for: day)?.activities.filter { !$0.kind.isRest && $0.kind != .biking }.reduce(0) { $0 + $1.durationMinutes } ?? 0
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
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("umbra-day-\(day).json")
        try dayPacketMaker(day)().write(to: url, options: .atomic)
        return url
    }

    /// Everything the file needs, gathered here; the returned closure does the slow part and may run anywhere.
    private func dayPacketMaker(_ day: DayKey) -> @Sendable () throws -> Data {
        let calendar = calendar, readings = readings, body = body, profile = profile
        let summary = self.summary(for: day), firmware = band.deviceInfo["firmware"]
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return {
            let start = day.startDate(in: calendar)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
            return try DayPacket.make(day: day, calendar: calendar, readings: readings.readings(from: start, to: end),
                                      body: body.samples(from: start, to: end), summary: summary, profile: profile,
                                      appVersion: version, firmware: firmware).encoded()
        }
    }

    /// What the app shows, one line per day: today and the 30 days before it.
    private var statsTable: String {
        DayStats.csv([summary(for: today)].compactMap { $0 } + history(before: today, days: 30), calendar: calendar)
    }

    func exportStats() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("umbra-stats-\(today).csv")
        try Data(statsTable.utf8).write(to: url, options: .atomic)
        return url
    }

    // MARK: - Automatic day files (Files → On My iPhone → Umbra → Day files)

    /// Keeps the last days and the stats table as files, without you doing anything.
    /// Runs when you leave the app. Yesterday is written again after a later sync; older days only when missing.
    func saveDayFiles() {
        guard !Self.isUITesting else { return }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Day files", isDirectory: true)
        var jobs: [(url: URL, make: @Sendable () throws -> Data)] = []
        for back in 1...3 {
            let day = today.adding(days: -back, calendar: calendar)
            guard summary(for: day) != nil else { continue }
            let url = folder.appendingPathComponent("umbra-day-\(day).json")
            let written = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
            if let written, back > 1 || (band.status.lastSync ?? .distantPast) <= written { continue }
            jobs.append((url, dayPacketMaker(day)))
        }
        let table = Data(statsTable.utf8)
        jobs.append((folder.appendingPathComponent("umbra-stats.csv"), { table }))

        let work = jobs
        let task = UIApplication.shared.beginBackgroundTask(withName: "Umbra day files")
        Task {
            await Task.detached(priority: .utility) {
                let files = FileManager.default
                do {
                    try files.createDirectory(at: folder, withIntermediateDirectories: true)
                    for job in work { try job.make().write(to: job.url, options: .atomic) }
                } catch {
                    AppLog.error("Day files: \(error.localizedDescription)", "app")
                }
                // Two months is plenty; the band's raw data stays anyway.
                let days = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("umbra-day-") }.sorted(by: >)
                for old in days.dropFirst(60) { try? files.removeItem(at: folder.appendingPathComponent(old)) }
            }.value
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}
