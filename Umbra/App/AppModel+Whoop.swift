import Foundation
import UmbraKit
import WidgetKit

/// Weights, pace of aging, the health report, the cycle and workout files.
extension AppModel {
    // MARK: Gym

    /// Your gym days, the next one first.
    var gymRotation: GymRotation {
        GymRotation.make(log: strengthLog, workouts: activityLog.manual, today: today, calendar: calendar)
    }

    /// The exercises of a gym day: your own list, or else what you did the last times.
    func gymPlan(for focus: GymFocus?) -> GymPlan {
        gymPlans.plan(for: focus, on: today, usual: gymRotation.days.first { $0.focus == focus }?.lifts ?? [])
    }

    /// Every change is kept, so the next time starts with your list.
    func changeGymPlan(for focus: GymFocus?, _ change: (inout GymPlan) -> Void) {
        var plan = gymPlan(for: focus)
        change(&plan)
        gymPlans.save(plan, for: focus, on: today)
    }

    /// Every saved set keeps the session going; the first one starts it.
    func savedSet(for focus: GymFocus?, opened: Date) {
        let now = Date()
        finishOldGym()
        if activeGym == nil { activeGym = ActiveGym(focus: focus, day: today, opened: opened, firstSet: now) }
        activeGym?.lastSet = now
    }

    /// Puts the session on your day as a gym workout.
    func finishGym() {
        guard let gym = activeGym else { return }
        activeGym = nil
        let trained = strengthLog.trained(on: gym.day)
        // Every set was taken back: there was no session.
        guard !trained.isEmpty else { return }
        logGym(title: gymRotation.titles[gym.day] ?? "Gym", start: gym.start, end: gym.end(finishedAt: Date()), focus: trained)
    }

    /// Forgot to tap Finish? A session without a set for hours is over.
    func finishOldGym() {
        if let gym = activeGym, !gym.isGoing(at: Date()) { finishGym() }
    }

    /// Your gym days and weights for the Coach.
    var strengthReport: [String] {
        var lines = ["Gym days, next one first: " + gymRotation.days.map { "\($0.title) (\($0.lastText.lowercased()))" }.joined(separator: ", ")
            + ". Not tied to a weekday: a skipped one stays next."]
        if !strengthLog.entries.isEmpty {
            let load = strengthLog.load(from: today.adding(days: -6, calendar: calendar), to: today)
            lines.append("Gym sets in the last 7 days: " + load.map { "\($0.part.title.lowercased()) \(String(format: "%g", $0.sets))" }.joined(separator: ", "))
            let best = strengthLog.recentLifts.prefix(5).compactMap { id in
                strengthLog.best(id).flatMap { best in LiftLibrary.lift(id).map { "\($0.name) \(best.set.text)" } }
            }
            if !best.isEmpty { lines.append("Best lifts: " + best.joined(separator: ", ")) }
        }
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
