import Foundation
import RecipeKit
import UmbraKit

/// What the Coach may control in the app besides sleep, activities and training: switches, theme, pages, the
/// shopping list, and undoing its own last change. What the words mean is worked out in UmbraKit (`CoachCommand`).
enum CoachUndo {
    case activities(what: String, before: ActivityLog, after: ActivityLog)
    case settings(what: String, before: AppSettings, after: AppSettings)
    case week(before: WeekPlan, after: WeekPlan)
}

extension AppModel {
    private struct Outcome {
        var symbol = "checkmark.circle.fill"
        var title = ""
        var detail = ""
        var day: DayKey?
        /// What the Coach says.
        var text: String
        var isDone = true

        static func no(_ text: String) -> Outcome { Outcome(text: text, isDone: false) }
    }

    /// Changes settings so that "undo" can put them back.
    func changeSettings(_ what: String, _ change: (inout AppSettings) -> Void) {
        let before = settings
        var copy = before
        change(&copy)
        guard copy != before else { return }
        apply(copy)
        coachUndo = .settings(what: what, before: before, after: copy)
    }

    private func apply(_ new: AppSettings) {
        let old = settings
        settings = new
        if new.broadcastHeartRate != old.broadcastHeartRate { setBroadcastHeartRate(new.broadcastHeartRate) }
        if new.alarmStrength != old.alarmStrength { setAlarmStrength(new.alarmStrength) }
    }

    /// Carries out a clear order and returns the Coach's answer.
    func carryOut(_ command: CoachCommand) -> String { outcome(of: command).text }

    /// The same for the AI: with a card in the chat, and a note that says whether it worked.
    func carryOutTool(_ command: CoachCommand) -> String {
        aiStatus = "Changing Umbra…"
        let result = outcome(of: command)
        guard result.isDone else { return "NOT DONE. " + result.text }
        showCard(.init(symbol: result.symbol, title: result.title, detail: result.detail, day: result.day))
        return "Done. " + result.text
    }

    func shoppingTool(_ text: String) -> String {
        guard settings.kitchenEnabled, settings.shoppingEnabled else {
            return "NOT DONE. The shopping list is off. Ask if you should turn it on (changeSetting shoppingList)."
        }
        let items = text.split(whereSeparator: { $0 == "," || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !items.isEmpty else { return "NOT DONE. Ask what they need." }
        aiStatus = "Writing your shopping list…"
        for item in items { kitchen.addToShopping(typed: item) }
        showCard(.init(symbol: "cart", title: "On your shopping list", detail: items.joined(separator: ", ")))
        return "Added to the shopping list: \(items.joined(separator: ", "))."
    }

    private func outcome(of command: CoachCommand) -> Outcome {
        switch command {
        case .combine(let request): return combineOutcome(request)
        case .undo: return undoOutcome()
        case let .turn(found, on):
            guard found.isOn(in: settings) != on else { return Outcome(title: found.title, detail: on ? "On" : "Off", text: "\(found.title) was already \(on ? "on" : "off").") }
            changeSettings(found.title) { found.set(on, in: &$0) }
            return Outcome(symbol: "switch.2", title: found.title, detail: on ? "On" : "Off", text: "\(found.title) is \(on ? "on" : "off") now." + (on ? found.caution.map { " " + $0 } ?? "" : ""))
        case .theme(let name):
            var picked: String?
            changeSettings("the theme") { picked = $0.chooseTheme(named: name) }
            guard let picked else {
                let all = AppTheme.allCases.map(\.title) + settings.customThemes.map(\.name).filter { !$0.isEmpty }
                return .no("Which theme? You have \(all.joined(separator: ", ")).")
            }
            return Outcome(symbol: "paintpalette", title: "Theme", detail: picked, text: "\(picked) is on.")
        case .open(let page): return openOutcome(page)
        case .alarmStrength(let strength):
            changeSettings("the alarm strength") { $0.alarmStrength = strength }
            return Outcome(symbol: "alarm", title: "Alarm strength", detail: strength.title, text: "Your alarm buzzes at \(strength.title.lowercased()) strength now.")
        case .sync:
            guard band.status.connection == .connected else { return .no("Your band isn't connected right now, so I can't sync.") }
            Task { await syncNow() }
            return Outcome(symbol: "arrow.triangle.2.circlepath", title: "Syncing", text: "Syncing your band now.")
        case .alarm(let order): return alarmOutcome(order)
        }
    }

    private func alarmOutcome(_ order: AlarmOrder) -> Outcome {
        switch order {
        case let .set(hour, minute):
            coachSetsAlarm(hour: hour, minute: minute)
        case .shift(let minutes):
            let moved = (settings.alarmHour * 60 + settings.alarmMinute + minutes + 1440) % 1440
            coachSetsAlarm(hour: moved / 60, minute: moved % 60)
        case .on, .off:
            changeSettings("the alarm") { $0.alarmIsOn = order == .on }
            applyAlarmToBand()
        }
        guard order != .off else {
            return Outcome(symbol: "alarm.waves.left.and.right", title: "Alarm off", text: "Your alarm is off. It stays off until you turn it on again.")
        }
        return Outcome(symbol: "alarm", title: "Alarm set", detail: sleepPlan.wakeTime, text: "Your alarm is set for \(sleepPlan.wakeTime).")
    }

    private func combineOutcome(_ request: CombineRequest) -> Outcome {
        let recent = recentActivities
        guard let found = request.resolve(in: recent, now: Date(), calendar: calendar) else {
            let workouts = recent.filter { !$0.kind.isRest }.map { "\($0.kind.title.lowercased()) \(timeRange($0.start, $0.end))" }
            return .no(workouts.isEmpty ? "I don't see any workouts today or yesterday, so there's nothing to combine."
                : "I don't see workouts close together. I have: \(workouts.joined(separator: ", ")).")
        }
        combine(found)
        let day = DayKey(found.start, calendar: calendar)
        let name = found.kind.title.lowercased(), time = timeRange(found.start, found.end)
        return Outcome(title: "Combined into \(name)", detail: time, day: day,
                       text: "Done. Those \(found.parts.count) are one \(found.kind == .activity ? "activity" : name + " activity") now, \(time). Say \"undo\" to split them again.")
    }

    private func undoOutcome() -> Outcome {
        guard let last = coachUndo else { return .no("There's nothing of mine to undo.") }
        coachUndo = nil
        func done(_ what: String) -> Outcome {
            Outcome(symbol: "arrow.uturn.backward", title: "Undone", detail: what, text: "Undone: \(what). It's back to how it was.")
        }
        // You changed something yourself in the meantime: putting the old state back would lose that.
        let changedSince = Outcome.no("You changed something there after me, so I left it alone.")
        switch last {
        case let .activities(what, before, after):
            guard activityLog.hasSameEntries(as: after) else { return changedSince }
            putBack(before)
            return done(what)
        case let .settings(what, before, after):
            guard settings == after else { return changedSince }
            apply(before)
            applyAlarmToBand()
            return done(what)
        case let .week(before, after):
            guard weekPlan == after else { return changedSince }
            weekPlan = before
            return done("your week")
        }
    }

    private func openOutcome(_ page: CoachPage) -> Outcome {
        switch page {
        case .home: show(day: today)
        case .yesterday: show(day: today.adding(days: -1, calendar: calendar))
        case .health: requestedTab = .health
        case .training: requestedTab = .training
        case .kitchen:
            guard settings.kitchenEnabled else { return .no("Kitchen is off. Say \"turn on Kitchen\" and I'll switch it on.") }
            requestedTab = .kitchen
        }
        coachOpen = false
        return Outcome(symbol: "arrow.right.circle", title: "Opened", detail: page.rawValue.capitalized, text: "I opened \(page.rawValue) for you.")
    }
}
