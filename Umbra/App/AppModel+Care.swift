import Foundation
import UmbraKit

/// Injuries, your training setup, the Bend-O-Meter and the scale. The rules live in UmbraKit; this only connects them.
extension AppModel {
    /// Your training setup, without the injuries when that page is switched off.
    var activeCare: TrainingCare { care.following(injuries: settings.injuriesEnabled) }
    var activeInjuries: [Injury] { activeCare.activeInjuries }

    /// Injuries Umbra wants a new number for today.
    var injuriesToCheck: [Injury] {
        let now = Date()
        return activeInjuries.filter { injury in
            guard let last = injury.checks.last?.date, !calendar.isDate(last, inSameDayAs: now) else { return false }
            let wait = InjuryAdvice.make(for: injury, now: now).checkAgainInDays
            return DayKey(now, calendar: calendar) >= DayKey(last, calendar: calendar).adding(days: wait, calendar: calendar)
        }
    }

    func logInjury(_ area: InjuryArea, side: Injury.Side, pain: Int, finding: String? = nil) {
        let now = Date()
        if let index = care.injuries.firstIndex(where: { $0.isActive && $0.area == area && $0.side == side }) {
            care.injuries[index].check(pain: pain, at: now, calendar: calendar)
            if let finding { care.injuries[index].finding = finding }
        } else {
            care.injuries.append(Injury(area: area, side: side, pain: pain, at: now, finding: finding))
        }
    }

    func checkInjury(_ id: String, pain: Int) {
        guard let index = care.injuries.firstIndex(where: { $0.id == id }) else { return }
        care.injuries[index].check(pain: pain, at: Date(), calendar: calendar)
    }

    func healInjury(_ id: String) {
        guard let index = care.injuries.firstIndex(where: { $0.id == id }) else { return }
        care.injuries[index].healedAt = Date()
    }

    func deleteInjury(_ id: String) { care.injuries.removeAll { $0.id == id } }

    // MARK: Gym

    func session(for workout: Workout) -> [SessionMove] { SessionBuilder.build(workout, care: activeCare) }

    func felt(_ feeling: MoveFeeling, on movementID: String) -> TrainingProgress.Change {
        care.progress.record(feeling, for: movementID)
    }

    // MARK: Bend-O-Meter

    var bend: BendMeter.Reading { BendMeter.reading(trainingLog, today: today, calendar: calendar) }

    var dailyBend: StretchRoutine {
        BendMeter.daily(bend, care: activeCare, day: calendar.ordinality(of: .day, in: .era, for: today.startDate(in: calendar)) ?? 0)
    }

    // MARK: The scale

    var weighInMoment: WeighInTiming.Moment {
        WeighInTiming.moment(now: Date(), wokeAt: summary(for: today)?.sleep?.wakeTime, lastWeighIn: weighIns.last?.date, calendar: calendar)
    }

    // MARK: Coach

    /// Injuries and what they mean today, for the AI.
    var careReport: String {
        guard settings.injuriesEnabled else { return "Injury log: switched off by the user." }
        guard !activeInjuries.isEmpty else { return "Injuries: none logged." }
        let now = Date()
        return "Injuries (Umbra already changes the gym moves around them):\n" + activeInjuries.map { injury in
            let advice = InjuryAdvice.make(for: injury, now: now)
            var line = "- \(injury.title), pain \(injury.pain)/10, \(injury.days(until: now)) days, rebuilding step: \(InjuryAdvice.stageNames[injury.stage]). \(advice.skip) Still fine: \(advice.still)"
            if let finding = injury.finding { line += " The body check fitted: \(finding)." }
            if let someone = advice.seeSomeone { line += " \(someone)" }
            return line
        }.joined(separator: "\n")
    }

    func logInjuryTool(area text: String, side: String, pain: Int?) -> String {
        guard settings.injuriesEnabled else {
            return "NOT DONE. The injury log is off, so nothing is saved and training isn't changed. Say that, and that they can turn it on in Profile → Settings → Training. Then give careful general advice."
        }
        guard let area = InjuryArea.find(in: text) else { return "NOT DONE. Ask where it hurts: \(InjuryArea.allCases.map(\.title).joined(separator: ", "))." }
        guard let pain, (0...10).contains(pain) else { return "NOT DONE. Ask how much it hurts from 0 to 10." }
        aiStatus = "Saving to your injury log…"
        let lower = side.lowercased()
        logInjury(area, side: lower.contains("left") ? .left : lower.contains("right") ? .right : .both, pain: pain)
        showCard(.init(symbol: "cross.case", title: "\(area.title), \(pain) out of 10", detail: "In your injury log. Training is adjusted."))
        return careReport
    }

    func bodyCheckTool(area text: String) -> String {
        guard settings.injuriesEnabled, settings.bodyChecksEnabled else { return "Body checks are off. The user can turn on Injuries, and then Find the cause, in Profile → Settings → Training." }
        guard let area = InjuryArea.find(in: text), let check = BodyCheck.check(area) else {
            return "There's no check for that. There is one for: \(BodyCheck.all.map(\.area.title).joined(separator: ", "))."
        }
        aiStatus = "Opening the check…"
        coachOpen = false
        Task {
            // The chat has to be gone before another page can open.
            try? await Task.sleep(for: .seconds(0.7))
            openCheck = check
        }
        return "The \(area.title.lowercased()) check is open now. Tell the user to follow it, and that it's a direction, not a diagnosis."
    }
}
