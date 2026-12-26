import Foundation
import UmbraKit
import WidgetKit

/// Weekly goals, weights, pace of aging, the health report, the cycle and workout files.
extension AppModel {
    // MARK: Goals

    var goalProgress: [WeeklyGoals.Progress] {
        guard !weeklyGoals.isEmpty else { return [] }
        let monday = self.monday(weeksAgo: 0)
        let days = (0..<todayWeekday).map { monday.adding(days: $0, calendar: calendar) }
        let stretched = days.filter { day in trainingLog.entries(on: day, calendar: calendar).contains(where: \.isStretch) }.count
        return weeklyGoals.progress(week: days.compactMap { summary(for: $0) }, stretchDays: stretched)
    }

    /// The parts you logged weights for on a workout's day, so "What did you train?" is already filled in.
    func loggedFocus(for workout: ActivitySummary) -> Set<GymFocus> {
        Set(strengthLog.trained(on: workout.day(calendar: calendar)))
    }

    /// Weights and goals for the Coach.
    var strengthReport: [String] {
        var lines: [String] = []
        if !strengthLog.entries.isEmpty {
            let load = strengthLog.load(from: today.adding(days: -6, calendar: calendar), to: today)
            lines.append("Gym sets in the last 7 days: " + load.map { "\($0.part.title.lowercased()) \(String(format: "%g", $0.sets))" }.joined(separator: ", "))
            let best = strengthLog.recentLifts.prefix(5).compactMap { id in
                strengthLog.best(id).flatMap { best in LiftLibrary.lift(id).map { "\($0.name) \(best.set.text)" } }
            }
            if !best.isEmpty { lines.append("Best lifts: " + best.joined(separator: ", ")) }
        }
        let goals = goalProgress
        if !goals.isEmpty { lines.append("Weekly goals: " + goals.map { "\($0.kind.title) \($0.text)" }.joined(separator: ", ")) }
        return lines
    }

    // MARK: Report

    /// Your last 30 or 180 days as a PDF.
    func exportReport(days length: Int) throws -> URL {
        let days = [summary(for: today)].compactMap { $0 } + history(before: today, days: 2 * length)
        let report = HealthReport.make(days: days, length: length, today: today, calendar: calendar)
        let start = today.adding(days: 1 - length, calendar: calendar)
        let shown = days.filter { !$0.isDemo && $0.day >= start }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("umbra-report-\(length)-days-\(today).pdf")
        try ReportPDF.make(report, days: shown, range: length > 30 ? .halfYear : .month, calendar: calendar).write(to: url, options: .atomic)
        return url
    }

    // MARK: Strava

    /// One workout as a file that Strava and Garmin Connect can open.
    func exportWorkout(_ workout: ActivitySummary) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(WorkoutFile.name(workout, calendar: calendar))
        try Data(WorkoutFile.tcx(workout, readings: readings.readings(from: workout.start, to: workout.end)).utf8).write(to: url, options: .atomic)
        return url
    }
}

// MARK: - The widget

extension AppModel {
    /// Hands today's numbers to the widget. Only wakes it when one of them changed.
    func updateWidget() {
        guard !Self.isUITesting else { return }
        let summary = summary(for: today)
        let real = summary?.isDemo == true ? nil : summary
        // 5 in the morning: up late still shows this day, and nobody wakes up to yesterday's recovery.
        let until = today.adding(days: 1, calendar: calendar).startDate(in: calendar).addingTimeInterval(5 * 3600)
        let numbers = WidgetNumbers(recovery: real?.recovery.map { Int($0.rounded()) },
                                    zone: real?.recoveryZone.map { $0 == .red ? 0 : $0 == .yellow ? 1 : 2 },
                                    sleep: real?.sleepPerformance.map { Int($0.rounded()) },
                                    strain: real?.dayStrain.map { ($0 * 10).rounded() / 10 }, until: until)
        if numbers.save() { WidgetCenter.shared.reloadAllTimelines() }
    }
}
