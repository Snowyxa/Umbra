import Foundation
import UmbraKit

/// The Training tab: your week, today's sessions adjusted to recovery, stretching and the gym.
extension AppModel {
    /// Today's training, adjusted to this morning's recovery.
    var trainingToday: TrainingDay {
        let summary = summary(for: today)
        let yesterday = self.summary(for: today.adding(days: -1, calendar: calendar))
        return TrainingDay.make(weekday: todayWeekday, plan: weekPlan,
                                recovery: summary?.isDemo == true ? nil : summary?.recovery,
                                yesterdayStrain: yesterday?.isDemo == true ? nil : yesterday?.dayStrain)
    }

    /// VO₂ max: where you are and the session that raises it.
    var cardioPlan: CardioPlan {
        let now = Date()
        let recent = [summary(for: today)].compactMap { $0 } + history(before: today, days: 30)
        let monday = self.monday(weeksAgo: 0)
        let peaks = recent.filter { !$0.isDemo }.compactMap { day in
            day.activities.filter { !$0.kind.isRest }.map { Double($0.maxHeartRate) }.max()
        }
        let formula = profile.maxHeartRate(on: now, calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let weekAgo = today.adding(days: -6, calendar: calendar)
        return CardioPlan.make(
            recentValues: recent.filter { $0.day >= weekAgo }.compactMap(\.vo2Max),
            age: profile.age(on: now, calendar: calendar), sex: profile.sex,
            maxHeartRate: MaxHeartRate.learned(dailyPeaks: peaks, floor: formula) ?? formula,
            weekZones: recent.filter { $0.day >= monday }.compactMap(\.zoneMinutes),
            todayZones: recent.first { $0.day == today }?.zoneMinutes,
            yesterdayZones: recent.first { $0.day == yesterday }?.zoneMinutes,
            recovery: summary(for: today)?.recovery,
            sportTomorrow: weekPlan.sessions(on: todayWeekday % 7 + 1).first { $0.kind == .tennis || $0.kind == .volleyball }?.title,
            calibration: recent.first?.calibration(Calibration.vo2MaxNights) ?? Calibration(nightsRecorded: 0, nightsNeeded: Calibration.vo2MaxNights)
        )
    }

    /// This week's HRV against your normal: needs two weeks of real nights (newest first, today included).
    var hrvTrend: HRVReadiness.Trend? {
        let nights = (0..<(HRVReadiness.rollingNights + HRVReadiness.baselineNights)).compactMap { offset -> Double? in
            guard let day = summary(for: today.adding(days: -offset, calendar: calendar)), !day.isDemo else { return nil }
            return day.hrv
        }
        return HRVReadiness.trend(nights: nights)
    }

    /// Of the day on screen, which after midnight can still be the evening before.
    var todayWeekday: Int { WeekPlan.weekday(of: today.startDate(in: calendar), calendar: calendar) }

    private func logDate(_ now: Date) -> Date { DayTurn.logDate(now: now, today: today, calendar: calendar) }

    var stretchStreak: Int { trainingLog.stretchStreak(today: today, calendar: calendar) }
    var stretchConsistency: Int { trainingLog.stretchConsistency(today: today, calendar: calendar) }

    /// What you finished today (sessions and stretch routines).
    var doneToday: [TrainingLog.Entry] { trainingLog.entries(on: today, calendar: calendar) }

    /// True when a planned session is done: finished here, or an activity of that kind is on today.
    func isDone(_ session: PlannedSession) -> Bool {
        if doneToday.contains(where: { $0.title == session.title }) { return true }
        guard let kind = session.kind.activityKind, session.kind != .mobility else { return false }
        // Two gym sessions on one day: only the one you finished here is done.
        if session.kind == .gym, weekPlan.sessions(on: todayWeekday).filter({ $0.kind == .gym }).count > 1 { return false }
        return summary(for: today)?.activities.contains { $0.kind == kind } ?? false
    }

    // MARK: Logging

    /// Monday to Sunday (this week: up to today), with what you did.
    func trainedWeek(weeksAgo: Int = 0) -> TrainedWeek {
        let monday = self.monday(weeksAgo: weeksAgo)
        var days: [Int: [ActivitySummary]] = [:]
        for weekday in 1...(weeksAgo == 0 ? todayWeekday : 7) {
            days[weekday] = summary(for: monday.adding(days: weekday - 1, calendar: calendar))?.activities ?? []
        }
        return TrainedWeek(days)
    }

    func monday(weeksAgo: Int) -> DayKey { today.adding(days: 1 - todayWeekday - 7 * weeksAgo, calendar: calendar) }

    /// Every sport, the ones you do most first.
    var workoutKinds: [ActivitySummary.Kind] { WorkoutShortcuts.all(logged: activityLog.manual, plan: weekPlan) }

    func suggestedMinutes(for kind: ActivitySummary.Kind) -> Int {
        WorkoutShortcuts.minutes(for: kind, logged: activityLog.manual, today: weekPlan.sessions(on: todayWeekday))
    }

    func logWorkout(_ kind: ActivitySummary.Kind, minutes: Int, end: Date) {
        _ = addActivity(kind: kind, start: end.addingTimeInterval(-Double(minutes) * 60), end: end)
        AppLog.info("Logged \(kind.rawValue) (\(minutes) min)", "training")
    }

    /// Resting burn per day and how it was worked out.
    var restingBurn: (kcal: Double, method: Energy.RestingMethod) {
        Energy.restingPerDay(weightKg: profile.weightKg, heightCm: profile.heightCm,
                             age: profile.age(on: Date(), calendar: calendar), sex: profile.sex,
                             composition: profile.bodyComposition)
    }

    // MARK: Finishing

    /// A stretch routine played to the end: logged, and added to your day as stretching.
    func finishRoutine(_ routine: StretchRoutine, startedAt start: Date) {
        let end = Date()
        let minutes = max(1, Int(end.timeIntervalSince(start) / 60))
        var log = trainingLog
        log.entries.append(.init(date: logDate(end), kind: .mobility, title: routine.title, minutes: minutes, isStretch: true, stretchIDs: routine.stretchIDs))
        trainingLog = log
        if end.timeIntervalSince(start) >= 120 {
            _ = addActivity(kind: .stretching, start: start, end: end)
        }
        AppLog.info("Finished stretch routine \(routine.id) (\(minutes) min)", "training")
    }

    /// A gym workout finished: logged, and added to your day as weightlifting.
    func finishWorkout(_ workout: Workout, startedAt start: Date) {
        let end = Date()
        let minutes = max(1, Int(end.timeIntervalSince(start) / 60))
        var log = trainingLog
        log.entries.append(.init(date: logDate(end), kind: .gym, title: workout.title, minutes: minutes, isStretch: false))
        trainingLog = log
        if end.timeIntervalSince(start) >= 300 {
            _ = addActivity(kind: .weightlifting, start: start, end: end)
        }
        AppLog.info("Finished workout \(workout.id) (\(minutes) min)", "training")
    }

    /// Tennis or volleyball done: added to today, ending now.
    func markSportDone(_ session: PlannedSession) {
        guard let kind = session.kind.activityKind else { return }
        let end = Date()
        let start = end.addingTimeInterval(-Double(max(15, session.minutes)) * 60)
        _ = addActivity(kind: kind, start: start, end: end)
        var log = trainingLog
        log.entries.append(.init(date: logDate(end), kind: session.kind, title: session.title, minutes: session.minutes, isStretch: false))
        trainingLog = log
    }

    // MARK: Changing the plan

    func setSessions(_ sessions: [PlannedSession], on weekday: Int) {
        var plan = weekPlan
        plan.days[weekday] = sessions
        weekPlan = plan
    }

    func addSession(_ session: PlannedSession, on weekday: Int) {
        var sessions = weekPlan.sessions(on: weekday).filter { $0.kind != .rest }
        if session.kind == .rest { sessions = [] }
        sessions.append(session)
        setSessions(sessions, on: weekday)
    }

    func removeSession(_ id: String, on weekday: Int) {
        setSessions(weekPlan.sessions(on: weekday).filter { $0.id != id }, on: weekday)
    }

    // MARK: For the Coach

    /// The week, today and stretching, as text for the AI.
    func trainingReport() -> String {
        let day = trainingToday
        var lines = ["Training today (\(WeekPlan.name(day.weekday))): \(day.sessions.map(\.title).joined(separator: " + ").nilIfEmpty ?? "nothing planned"). \(day.headline). \(day.advice)"]
        if let trend = hrvTrend { lines.append("HRV this week vs their 30-night normal: \(trend.rawValue). \(trend.advice)") }
        if let warmUp = day.warmUp { lines.append("Suggested warm-up: \(warmUp.title) (\(warmUp.lengthText))") }
        if let coolDown = day.coolDown { lines.append("Suggested stretch after: \(coolDown.title) (\(coolDown.lengthText))") }
        let done = doneToday.map(\.title)
        lines.append("Done today: \(done.isEmpty ? "nothing yet" : done.joined(separator: ", "))")
        lines.append("Stretch streak: \(stretchStreak) days, stretched \(stretchConsistency)% of the last 2 weeks")
        lines.append("Bend-O-Meter (whole-body flexibility, last week): \(bend.score) of 100, stiffest: \(bend.stiffest.rawValue)")
        let cardio = cardioPlan
        if let value = cardio.value {
            lines.append("VO2 max (estimate): \(value), middle for their age \(cardio.average). To raise it: 4 x 4 min at \(cardio.steps[1].heartRate.lowerBound)-\(cardio.steps[1].heartRate.upperBound) bpm with 3 easy min between, once or twice a week. Today: \(cardio.today)")
        }
        lines.append(careReport)
        lines.append("Usual week:\n" + weekPlan.text)
        return lines.joined(separator: "\n")
    }

    /// What's on the visible tab, in one or two lines.
    var screenSummary: String {
        switch visibleTab {
        case .home, .health:
            let state = dashboard
            return state.rings.map { "\($0.title.capitalized) \($0.value)" }.joined(separator: ", ")
                + "; " + state.stats.map { "\($0.title) \($0.value)" }.joined(separator: ", ")
        case .training:
            let day = trainingToday
            return "today's training: \(day.sessions.map(\.title).joined(separator: " + ").nilIfEmpty ?? "nothing planned"). \(day.headline)."
        case .kitchen:
            return "their recipe box."
        }
    }

    /// Short lines the shadow says on the Profile page.
    var shadowLines: [String] {
        var lines: [String] = []
        let first = profile.name.split(separator: " ").first.map(String.init)
        lines.append(first.map { "Hey \($0)!" } ?? "Hey there!")
        if let recovery = summary(for: today)?.recovery {
            lines.append(recovery >= 67 ? "Recovery \(Int(recovery))%. Go hard today." : recovery < 34 ? "Recovery \(Int(recovery))%. Easy day." : "Recovery \(Int(recovery))%. Steady day.")
        }
        if stretchStreak > 0 { lines.append("\(stretchStreak)-day stretch streak!") } else { lines.append("Stretched today?") }
        let day = trainingToday
        if let first = day.sessions.first, first.kind != .rest { lines.append("\(first.title) today.") } else if !weekPlan.isEmpty { lines.append("Rest day. Recover well.") }
        lines.append(contentsOf: ["Drink some water.", "Sleep is training too.", "Strong, not just big.", "Tap me in the chat."])
        // A little game flavour, mixed in between the useful lines.
        let lore = [
            "A wild Umbra appeared!", "Umbra used Rest. It's super effective!", "Allergic to skipped stretches.",
            "Gastly → Haunter → Gengar. You → stronger.", "I hide in your shadow, like Gengar.", "Shadow Ball charged. Go train!",
            "Umbra learned Recover!", "Snorlax would approve of that sleep.", "Gotta stretch 'em all!",
            "It's not very effective… skipping leg day.", "Your HP is full. Mostly.", "Haunter tip: lights off before midnight.",
            "I'm level 5. You're levelling up too.", "Boo! …did your heart rate spike?", "Even legends need rest days.",
            "Using Agility: tennis footwork time.", "Night Shade? No, just night sleep.",
        ]
        var mixed: [String] = []
        var loreIndex = Int(Date().timeIntervalSince1970 / 3600) % lore.count   // a different start every hour
        for line in lines {
            mixed.append(line)
            mixed.append(lore[loreIndex % lore.count]); loreIndex += 1
            mixed.append(lore[loreIndex % lore.count]); loreIndex += 1
        }
        return mixed
    }

    // MARK: Tools

    func trainingTool() -> String {
        aiStatus = "Reading your training…"
        return trainingReport()
    }

    func planDayTool(day: String, sessions text: String) -> String {
        guard let weekday = WeekPlan.weekday(from: day, today: todayWeekday) else {
            return "NOT DONE. Which day? Use a weekday name."
        }
        let sessions = WeekPlan.sessions(from: text)
        guard !sessions.isEmpty else {
            return "NOT DONE. Sessions must be words like: gym lower, gym upper, gym full, prehab, tennis 120, volleyball 90, stretch hips, rest."
        }
        aiStatus = "Changing your week…"
        let before = weekPlan
        setSessions(sessions.contains { $0.kind == .rest } ? [PlannedSession(kind: .rest)] : sessions, on: weekday)
        coachUndo = .week(before: before, after: weekPlan)
        let titles = weekPlan.sessions(on: weekday).map(\.title).joined(separator: " + ")
        showCard(.init(symbol: "calendar", title: "\(WeekPlan.name(weekday)) planned", detail: titles))
        return "\(WeekPlan.name(weekday)) is now: \(titles)."
    }

    func findTrainingTool(_ topic: String) -> String {
        aiStatus = "Finding exercises…"
        let movements = TrainingLibrary.find(topic)
        let routines = StretchLibrary.find(topic)
        guard !movements.isEmpty || !routines.isEmpty else {
            return "Nothing in the library for that. Ask what they want to improve (jumping, serve, speed, strength) or which body part."
        }
        var lines: [String] = []
        if !movements.isEmpty {
            lines.append("Exercises:")
            lines += movements.prefix(5).map { "- \($0.name), \($0.dose). \($0.why)" }
        }
        if let routine = routines.first {
            lines.append("Stretch routine: \(routine.title) (\(routine.lengthText)) in the Training tab.")
        }
        showCard(.init(symbol: "figure.strengthtraining.functional", title: "For \(topic)",
                       detail: (movements.prefix(3).map(\.name) + routines.prefix(1).map(\.title)).joined(separator: " · ")))
        return lines.joined(separator: "\n")
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

extension HRVReadiness.Trend {
    var title: String {
        switch self {
        case .above: "HRV above your normal"
        case .normal: "HRV at your normal"
        case .below: "HRV below your normal"
        }
    }

    var advice: String {
        switch self {
        case .above: "Your body is coping well this week. Good room to push."
        case .normal: "A steady week. Train as planned."
        case .below: "Tiredness is building this week. Ease off and favour rest and stretching."
        }
    }
}
