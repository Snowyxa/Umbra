import Foundation
import UmbraKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The Companion's language model: Apple's on-device model (iOS 26, Apple Intelligence on).
/// It runs on the phone, free, with nothing sent anywhere. It changes the app only through
/// the tools below, which call the same AppModel functions as the buttons do.
/// When the model isn't available, AppModel falls back to `CompanionIntent`, the built-in parser.
@MainActor
final class CompanionAI {
    /// What the actions do. AppModel fills these in.
    struct Actions {
        var setAlarm: @MainActor @Sendable (Int, Int) -> String
        var setAlarmOn: @MainActor @Sendable (Bool) -> String
        var setGoal: @MainActor @Sendable (SleepGoal) -> String
        var logActivity: @MainActor @Sendable (ActivitySummary.Kind, Int, Int, Int, Int) -> String
        /// Which one (kind, and its time when known), then what changes: start, end, kind.
        var editActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?, ClockTime?, ClockTime?, ActivitySummary.Kind?) -> String
        var deleteActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?) -> String
        var today: @MainActor @Sendable () -> String
        var remember: @MainActor @Sendable (String, String) -> String
        /// Adds what's known about an activity to a draft; logs it once start and length are known.
        var draftActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?, ClockTime?, Int?) -> String = { _, _, _, _ in "" }
        /// Exercises from the built-in library for an ache or a goal.
        var suggestExercises: @MainActor @Sendable (String) -> String = { _ in "" }
        /// Changes weight (kg) and/or height (cm) in the profile.
        var updateBody: @MainActor @Sendable (Double?, Double?) -> String = { _, _ in "" }
        /// Looks something up online.
        var lookUp: @MainActor @Sendable (String) async -> String = { _ in "" }
        /// Today's training, the week and stretching.
        var training: @MainActor @Sendable () -> String = { "" }
        /// Plans a weekday: (day, sessions in words).
        var planDay: @MainActor @Sendable (String, String) -> String = { _, _ in "" }
        /// Athletic exercises and stretch routines for a goal, sport or body part.
        var findTraining: @MainActor @Sendable (String) -> String = { _ in "" }
        /// Saves where it hurts: (area, side, pain 0–10).
        var logInjury: @MainActor @Sendable (String, String, Int?) -> String = { _, _, _ in "" }
        /// Opens the guided body check for an area.
        var bodyCheck: @MainActor @Sendable (String) -> String = { _ in "" }
        /// Combining activities, undo, switches, theme, opening a page.
        var carryOut: @MainActor @Sendable (CoachCommand) -> String = { _ in "" }
        /// Puts things on the shopping list.
        var addToShopping: @MainActor @Sendable (String) -> String = { _ in "" }
    }

    private let actions: Actions
    private var session: AnyObject?

    init(actions: Actions) {
        self.actions = actions
    }

    /// True when Apple's on-device model can be used on this iPhone right now.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemLanguageModel.default.isAvailable
        }
        #endif
        return false
    }

    /// Why it isn't available, in plain words (for the small status line).
    static var statusText: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return "Apple Intelligence"
            case .unavailable(.appleIntelligenceNotEnabled): return "Basic mode · turn on Apple Intelligence for AI"
            case .unavailable(.modelNotReady): return "Basic mode · AI model is still downloading"
            case .unavailable(.deviceNotEligible): return "Basic mode · this iPhone has no on-device AI"
            default: return "Basic mode"
            }
        }
        #endif
        return "Basic mode · on-device AI needs iOS 26"
    }

    /// Forgets the conversation (a new chat).
    func reset() {
        session = nil
    }

    /// Loads the model before the first question, so the first answer comes faster.
    func prewarm(instructions: String) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            currentSession(instructions: instructions).prewarm()
        }
        #endif
    }

    /// Answers, calling `partial` with the text so far while it's being written.
    func respond(to text: String, instructions: String, partial: @MainActor (String) -> Void) async throws -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                return try await stream(text, in: currentSession(instructions: instructions), partial: partial)
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                // Long chat: start fresh and try once more.
                session = nil
                return try await stream(text, in: currentSession(instructions: instructions), partial: partial)
            }
        }
        #endif
        throw CancellationError()
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func currentSession(instructions: String) -> LanguageModelSession {
        if let existing = session as? LanguageModelSession { return existing }
        let made = LanguageModelSession(tools: tools(), instructions: instructions)
        session = made
        return made
    }

    @available(iOS 26.0, *)
    private func stream(_ text: String, in session: LanguageModelSession, partial: @MainActor (String) -> Void) async throws -> String {
        var latest = ""
        for try await snapshot in session.streamResponse(to: text) {
            latest = snapshot.content
            partial(latest)
        }
        return latest
    }
    #endif

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private func tools() -> [any Tool] {
        [
            SetAlarmTool(action: actions.setAlarm),
            AlarmSwitchTool(action: actions.setAlarmOn),
            SleepGoalTool(action: actions.setGoal),
            LogActivityTool(action: actions.logActivity),
            EditActivityTool(action: actions.editActivity),
            DeleteActivityTool(action: actions.deleteActivity),
            TodayTool(action: actions.today),
            RememberTool(action: actions.remember)
        ]
    }
    #endif

    /// The model's standing instructions, with today's context. Only the rules and examples for what the
    /// message is about: every line costs memory (see `CoachBudget`).
    static func instructions(name: String, now: Date, calendar: Calendar, topics: [CoachTopic], memory: String = "", today: String = "",
                             body: String = "", canLookUp: Bool = false, training: String = "") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        let who = name.trimmingCharacters(in: .whitespaces).isEmpty ? "the user" : name

        var rules = [
            "Questions about sleep, recovery, strain or HRV: answer from \"Today so far\" below. Never invent a number.",
            "Feedback: compare with their usual, one reason, one thing to do.",
            "rememberFact is only for lasting things (goals, weekly routine). Never for something they did today.",
            "A message may start with [the screen they opened you from]. Use it to know what \"this\" or \"here\" means."
        ]
        if canLookUp { rules.append("A fact you're not sure about: call lookUp, then answer from it in your own words.") }
        var examples = [
            "User: How did I sleep?\nCoach: 6:40 of the 7:50 you needed, a bit under your usual. Aim for bed by 23:00 tonight."
        ]
        for topic in topics {
            switch topic {
            case .log:
                rules.append("Something about an activity that is already in \"Today so far\": never log it again. Wrong time or kind: editActivity. "
                    + "Gone: deleteActivity. Pieces of one session: combineActivities. You know their times, so don't ask for them.")
                rules.append("They did a workout, sport, nap or sleep: call logActivity with the kind right away, plus start, end or minutes ONLY if they said them. "
                    + "The app keeps a draft and tells you what is missing. Ask for that, then call logActivity again with their answer. Never invent a time.")
                examples.append("User: i trained legs today\nCoach: (calls logActivity kind=weightlifting) Leg day, nice! What time did you start, and how long did you train?\n"
                    + "User: 17:00 for an hour\nCoach: (calls logActivity kind=weightlifting start=17:00 minutes=60) Added weightlifting today, 17:00-18:00.\n"
                    + "User: the activity at 14:46 was tennis\nCoach: (calls editActivity kind=activity at=14:46 newKind=tennis) Fixed, that one is tennis now.")
            case .sleep:
                rules.append("Alarm or sleep goal: call setAlarm, setAlarmOn, setAlarmStrength or setSleepGoal.")
            case .training:
                rules.append("What to train, better exercises, jumping higher, a faster serve, stretching: call findTraining and answer from it. Never invent exercises.")
                rules.append("They want to change their week: call planDay.")
                examples.append("User: put volleyball on tuesday\nCoach: (calls planDay day=tuesday sessions=volleyball 90) Done, Tuesday is volleyball now.")
            case .body:
                rules.append("Something hurts: ask where, which side and how much from 0 to 10, then call logInjury and share what it says in short lines. "
                    + "They want to know the cause: call bodyCheck. Never diagnose. Exercises for an ache: call suggestExercises.")
                rules.append("They tell you their weight or height: call updateBody.")
            case .app:
                rules.append("Something in the app on, off or different: call changeSetting, setTheme, openPage or addToShoppingList. They regret your last change: call undo. "
                    + "Other settings, deleting data and the band itself: you can't, they are in Profile.")
                examples.append("User: my knee hurts after tennis\nCoach: Sorry to hear that. Left or right, and how much from 0 to 10?\n"
                    + "User: left, 5\nCoach: (calls logInjury area=knee side=left pain=5) Saved. No jumps for 2 days, then we look again.")
            }
        }
        var parts = ["""
        You are Umbra's Coach, a calm, brief coach inside a fitness app that reads a WHOOP band. You talk to \(who).
        It is now \(formatter.string(from: now)).
        Use the tools to change things in the app. Never claim you changed something without calling a tool.

        Rules:
        \(rules.map { "- " + $0 }.joined(separator: "\n"))

        Examples:
        \(examples.joined(separator: "\n"))

        Times are 24-hour "HH:mm". Answer in two or three short sentences, in the user's language. You are not a doctor.
        """]
        if !body.isEmpty { parts.append("Their body: " + body) }
        if !memory.isEmpty { parts.append("What you know about \(who):\n" + memory) }
        if !today.isEmpty { parts.append("Today so far:\n" + today) }
        if !training.isEmpty { parts.append(training) }
        return parts.joined(separator: "\n")
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
private struct SetAlarmTool: Tool {
    let name = "setAlarm"
    let description = "Sets the band's wake-up alarm and turns it on."
    let action: @MainActor @Sendable (Int, Int) -> String

    @Generable
    struct Arguments {
        @Guide(description: "Hour in 24-hour time", .range(0...23))
        var hour: Int
        @Guide(description: "Minute", .range(0...59))
        var minute: Int
    }

    func call(arguments: Arguments) async throws -> String {
        await action(arguments.hour, arguments.minute)
    }
}

@available(iOS 26.0, *)
private struct AlarmSwitchTool: Tool {
    let name = "setAlarmOn"
    let description = "Turns the wake-up alarm on or off without changing its time."
    let action: @MainActor @Sendable (Bool) -> String

    @Generable
    struct Arguments {
        @Guide(description: "true to turn the alarm on, false to turn it off")
        var on: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        await action(arguments.on)
    }
}

@available(iOS 26.0, *)
private struct SleepGoalTool: Tool {
    let name = "setSleepGoal"
    let description = "Sets tomorrow's sleep goal: peak (100% of sleep need), perform (85%) or getBy (70%)."
    let action: @MainActor @Sendable (SleepGoal) -> String

    @Generable
    struct Arguments {
        @Guide(description: "One of: peak, perform, getBy", .anyOf(["peak", "perform", "getBy"]))
        var goal: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard let goal = SleepGoal(rawValue: arguments.goal) else { return "Unknown goal. Use peak, perform or getBy." }
        return await action(goal)
    }
}

/// Shared parsing for "HH:mm" arguments.
private func clock(_ text: String) -> (Int, Int)? {
    CompanionIntent.clockTime(text).map { ($0.hour, $0.minute) }
}

private func kind(_ text: String) -> ActivitySummary.Kind {
    ActivitySummary.Kind(rawValue: text.lowercased()) ?? ActivitySummary.Kind.find(in: text) ?? .activity
}

@available(iOS 26.0, *)
private struct LogActivityTool: Tool {
    let name = "logActivity"
    let description = "Adds a sleep, nap or workout that happened between two clock times in the last 24 hours."
    let action: @MainActor @Sendable (ActivitySummary.Kind, Int, Int, Int, Int) -> String

    @Generable
    struct Arguments {
        @Guide(description: "What it was. One of: sleep, nap, tennis, padel, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity")
        var kind: String
        @Guide(description: "Start time, 24-hour HH:mm")
        var start: String
        @Guide(description: "End time, 24-hour HH:mm")
        var end: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard let start = clock(arguments.start), let end = clock(arguments.end) else { return "Times must be HH:mm." }
        return await action(kind(arguments.kind), start.0, start.1, end.0, end.1)
    }
}

@available(iOS 26.0, *)
private struct EditActivityTool: Tool {
    let name = "editActivity"
    let description = "Changes the start and end time of the most recent activity of a kind (today or last night)."
    let action: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?, ClockTime?, ClockTime?, ActivitySummary.Kind?) -> String

    @Generable
    struct Arguments {
        @Guide(description: "Which activity: one of sleep, nap, tennis, padel, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity, or any for the most recent")
        var kind: String
        @Guide(description: "New start time, 24-hour HH:mm")
        var start: String
        @Guide(description: "New end time, 24-hour HH:mm")
        var end: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard let start = clock(arguments.start), let end = clock(arguments.end) else { return "Times must be HH:mm." }
        let which = arguments.kind.lowercased() == "any" ? nil : kind(arguments.kind)
        return await action(which, nil, ClockTime(hour: start.0, minute: start.1, isExact: true),
                            ClockTime(hour: end.0, minute: end.1, isExact: true), nil)
    }
}

@available(iOS 26.0, *)
private struct DeleteActivityTool: Tool {
    let name = "deleteActivity"
    let description = "Deletes the most recent activity of a kind (today or last night)."
    let action: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?) -> String

    @Generable
    struct Arguments {
        @Guide(description: "Which activity: one of sleep, nap, tennis, padel, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity, or any for the most recent")
        var kind: String
    }

    func call(arguments: Arguments) async throws -> String {
        await action(arguments.kind.lowercased() == "any" ? nil : kind(arguments.kind), nil)
    }
}

@available(iOS 26.0, *)
private struct TodayTool: Tool {
    let name = "getToday"
    let description = "Today's numbers: recovery, sleep, strain, HRV, resting heart rate, activities with times, alarm and bedtime."
    let action: @MainActor @Sendable () -> String

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        await action()
    }
}

@available(iOS 26.0, *)
private struct RememberTool: Tool {
    let name = "rememberFact"
    let description = "Remember something lasting the user told you about themselves (a goal, their training week, an injury, how they like feedback)."
    let action: @MainActor @Sendable (String, String) -> String

    @Generable
    struct Arguments {
        @Guide(description: "One of: goals, training, schedule, body, sleep, coaching, life")
        var category: String
        @Guide(description: "The fact in one short sentence, e.g. 'Plays tennis on weekends'")
        var fact: String
    }

    func call(arguments: Arguments) async throws -> String {
        await action(arguments.category, arguments.fact)
    }
}
#endif
