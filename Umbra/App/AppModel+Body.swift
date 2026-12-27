import Foundation
import UIKit
import UmbraKit

/// Weight over time next to training, and the one-day file for checking the numbers.
extension AppModel {
    /// Minutes trained that day: from the band's activities, or from the Training tab when that's more.
    func trainingMinutes(on day: DayKey) -> Int {
        let measured = summary(for: day)?.activities.filter { ($0.kind.isTraining || $0.kind == .stretching) && $0.kind != .biking }.reduce(0) { $0 + $1.durationMinutes } ?? 0
        let logged = trainingLog.entries(on: day, calendar: calendar).filter { !$0.isStretch }.reduce(0) { $0 + $1.minutes }
        return max(measured, logged)
    }

    /// The last 8 weeks: training and weight side by side.
    var bodyWeeks: [BodyTrend.Week] {
        BodyTrend.weeks(weighIns, today: today, count: 8, calendar: calendar,
                               trainingMinutes: { trainingMinutes(on: $0) })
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

    enum ExportSpan: Sendable { case last24Hours, last7Days }

    /// The last day or week in one JSON file, to check the numbers with. Made off the main thread: a week is a lot of seconds.
    func export(_ span: ExportSpan) async throws -> URL {
        let now = Date()
        let from = now.addingTimeInterval(span == .last24Hours ? -86400 : -7 * 86400)
        let calendar = calendar
        // Yesterday for 24 hours; the day a week ago is a partial one, so it's left to the cut below.
        let days = ((0...(span == .last24Hours ? 1 : 7)).reversed()).map { DayKey(now, calendar: calendar).adding(days: -$0, calendar: calendar) }
        let makers = days.filter { builtSummary(for: $0) != nil }.map { (day: $0, make: dayPacketMaker($0)) }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(span == .last24Hours ? "umbra-day-24h-\(today).json" : "umbra-day-week-\(today).json")
        phone.measure()
        let battery = band.batteryLog.csvLines, load = phone.log.csvLines
        try await Task.detached(priority: .userInitiated) {
            let packets = try makers.map { try $0.make().since(from, day: $0.day, calendar: calendar) }.filter { !$0.minutes.isEmpty }
            try DayPacketBundle(from: from, to: now, days: packets, battery: battery, phone: load).encoded().write(to: url, options: .atomic)
        }.value
        return url
    }

    /// Everything the file needs, gathered here; the returned closure does the slow part and may run anywhere.
    private func dayPacketMaker(_ day: DayKey) -> @Sendable () throws -> DayPacket {
        let calendar = calendar, readings = readings, body = body, profile = profile
        let summary = builtSummary(for: day), firmware = band.deviceInfo["firmware"]
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return {
            let start = day.startDate(in: calendar)
            let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
            return try DayPacket.make(day: day, calendar: calendar, readings: readings.readings(from: start, to: end),
                                      body: body.samples(from: start, to: end), summary: summary, profile: profile,
                                      appVersion: version, firmware: firmware)
        }
    }

    /// What the app shows, one line per day: today and the 30 days before it.
    private var statsTable: String {
        DayStats.csv([summary(for: today)].compactMap { $0 } + history(before: today, days: 30), calendar: calendar)
    }

    /// The band's battery and the load on the phone, for the error log: how it's doing and the tables per day.
    var batteryReport: String {
        let band = band
        return """
        Band: firmware \(band.deviceInfo["firmware"] ?? "?") · battery \(band.status.batteryPercent.map { "\($0)%" } ?? "?") · \(band.batteryPace.daysPerCharge.map { String(format: "%.1f days a charge", $0) } ?? "pace not known yet") · broadcast \(settings.broadcastHeartRate ? "on" : "off")

        ===== BAND BATTERY PER DAY =====
        \(band.batteryLog.csv)
        ===== WHAT UMBRA ASKED OF THE PHONE PER DAY =====
        \(phone.log.csv)
        """
    }

    func exportStats() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("umbra-stats-\(today).csv")
        try Data(statsTable.utf8).write(to: url, options: .atomic)
        return url
    }

    // MARK: - Automatic day files (Files → On My iPhone → Umbra → Day files)

    /// Everything a day file is made from.
    struct DayFileSource: Equatable {
        var day: DayKey
        var summary: DaySummary?
        var profile: UserProfile
        /// How big the band's files of that day are. The same size means nothing was added.
        var heartBytes: Int?
        var motionBytes: Int?
    }

    /// Keeps the last days and the stats table as files, without you doing anything.
    /// Runs when you leave the app. Yesterday is only written again when something about it changed: that file is a
    /// whole day of seconds, and you leave the app many times a day. Older days only when missing.
    func saveDayFiles() {
        guard !Self.isUITesting else { return }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Day files", isDirectory: true)
        var jobs: [(url: URL, make: @Sendable () throws -> Data)] = []
        var yesterday: DayFileSource?
        for back in 1...3 {
            let day = today.adding(days: -back, calendar: calendar)
            guard let summary = summary(for: day) else { continue }
            let url = folder.appendingPathComponent("umbra-day-\(day).json")
            let isWritten = FileManager.default.fileExists(atPath: url.path)
            if back == 1 {
                let source = DayFileSource(day: day, summary: summary, profile: profile,
                                           heartBytes: readings.sizes()[day], motionBytes: body.sizes()[day])
                if isWritten, source == savedDayFile { continue }
                yesterday = source
            } else if isWritten {
                continue
            }
            let make = dayPacketMaker(day)
            jobs.append((url, { try make().encoded() }))
        }
        let table = Data(statsTable.utf8)
        jobs.append((folder.appendingPathComponent("umbra-stats.csv"), { table }))
        let battery = Data(band.batteryLog.csv.utf8)
        jobs.append((folder.appendingPathComponent("umbra-battery.csv"), { battery }))
        let load = Data(phone.log.csv.utf8)
        jobs.append((folder.appendingPathComponent("umbra-phone.csv"), { load }))

        let work = jobs, made = yesterday
        let task = UIApplication.shared.beginBackgroundTask(withName: "Umbra day files")
        Task {
            let isSaved = await Task.detached(priority: .utility) { () -> Bool in
                let files = FileManager.default
                var allWritten = true
                do {
                    try files.createDirectory(at: folder, withIntermediateDirectories: true)
                    for job in work { try job.make().write(to: job.url, options: .atomic) }
                } catch {
                    allWritten = false
                    AppLog.error("Day files: \(error.localizedDescription)", "app")
                }
                // Two months is plenty; the band's raw data stays anyway.
                let days = ((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasPrefix("umbra-day-") }.sorted(by: >)
                for old in days.dropFirst(60) { try? files.removeItem(at: folder.appendingPathComponent(old)) }
                return allWritten
            }.value
            if isSaved, let made { savedDayFile = made }
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}
