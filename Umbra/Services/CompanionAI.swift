import Foundation
import UmbraKit

/// What Umbra's own model (see `LocalCompanion`) is told, and what it may do in the app.
/// It changes things only through these actions, which call the same AppModel functions as the buttons do.
@MainActor
enum CompanionAI {
    /// What the actions do. AppModel fills these in.
    struct Actions {
        var setAlarm: @MainActor @Sendable (Int, Int) -> String
        var setAlarmOn: @MainActor @Sendable (Bool) -> String
        var setGoal: @MainActor @Sendable (SleepGoal) -> String
        /// Which one (kind, and its time when known), then what changes: start, end, kind.
        var editActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?, ClockTime?, ClockTime?, ActivitySummary.Kind?) -> String
        var deleteActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?) -> String
        var remember: @MainActor @Sendable (String, String) -> String
        /// Adds what's known about an activity to a draft; logs it once start and length are known.
        var draftActivity: @MainActor @Sendable (ActivitySummary.Kind?, ClockTime?, ClockTime?, Int?) -> String = { _, _, _, _ in "" }
        /// Exercises from the built-in library for an ache or a goal.
        var suggestExercises: @MainActor @Sendable (String) -> String = { _ in "" }
        /// Changes weight (kg) and/or height (cm) in the profile.
        var updateBody: @MainActor @Sendable (Double?, Double?) -> String = { _, _ in "" }
        /// Looks something up online.
        var lookUp: @MainActor @Sendable (String) async -> String = { _ in "" }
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

    /// The model's standing instructions, with today's context. Only the rules and examples for what the
    /// message is about: every line costs memory (see `CoachBudget`).
    static func instructions(name: String, now: Date, calendar: Calendar, topics: [CoachTopic], memory: String = "", today: String = "",
                             body: String = "", training: String = "", facts: String = "", screen: String = "", isEnglishOnly: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        let who = name.trimmingCharacters(in: .whitespaces).isEmpty ? "the user" : name

        var rules = [
            "Questions about sleep, recovery, strain or HRV: answer from \"Today so far\" below. Never invent a number.",
            "Feedback: compare with their usual, one reason, one thing to do.",
            "They tell you a lasting goal, habit or routine (\"I want to...\", \"I always...\"): call rememberFact right away, don't ask first. Never for something they did today.",
            "After a change: say in one sentence what changed. No praise, nothing about their recovery."
        ]
        // Only when there is something: every line costs memory.
        if !facts.isEmpty {
            rules.append("This question: answer only from \"Worked out for this question\" below. Those numbers are right, so don't calculate. "
                + "Say what it means in plain words and end with one thing to do.")
        } else {
            rules.append("Asked about an earlier day or week without numbers below: say you don't have them.")
        }
        rules.append("General questions (training, food, supplements, what a word means): you know these yourself, so give a real, useful answer right away. You don't need a tool for that.")
        rules.append("Something you have no tool for, like deleting all data or resetting the band: say you can't do that and that it's in Profile.")
        var examples = [
            "User: How did I sleep?\nCoach: 6:40 of the 7:50 you needed, a bit under your usual. Aim for bed by 23:00 tonight."
        ]
        for topic in topics {
            switch topic {
            case .log:
                rules.append("Something about an activity that is already in \"Today so far\": never log it again. Wrong time, kind or muscles: editActivity. "
                    + "Gone: deleteActivity. Pieces of one session: combineActivities. You know their times, so don't ask for them.")
                rules.append("They did a workout, sport, nap or sleep: call logActivity with the kind right away, plus start, end or minutes ONLY if they said them. "
                    + "The app keeps a draft and tells you what is missing. Ask for that, then call logActivity again with their answer. Never invent a time. "
                    + "The app saves which muscles they name by itself, and knows the times of workouts it found.")
                examples.append("User: i trained legs today\nCoach: (calls logActivity kind=weightlifting) Leg day, nice! What time did you start, and how long did you train?\n"
                    + "User: 17:00 for an hour\nCoach: (calls logActivity kind=weightlifting start=17:00 minutes=60) Added weightlifting today, 17:00-18:00.\n"
                    + "User: the activity at 14:46 was tennis\nCoach: (calls editActivity kind=activity at=14:46 newKind=tennis) Fixed, that one is tennis now.")
            case .sleep:
                rules.append("Alarm: call setAlarm, setAlarmOn or setAlarmStrength. Sleep goal: call setSleepGoal with peak (the best, most sleep), "
                    + "perform (normal) or getBy (the least). Only change what they asked for.")
            case .training:
                rules.append("What to train next or which muscles: answer with the first one of \"Gym days\" below. How to raise VO2 max: answer from the VO2 max line below.")
                rules.append("Exercises to get better at something, jumping higher, a faster serve, stretching: call findTraining and answer from it. Never invent exercises.")
                rules.append("They want something else on a weekday, also \"from now on\": call planDay, not rememberFact. A day off is rest.")
                examples.append("User: put volleyball on tuesday\nCoach: (calls planDay day=tuesday sessions=volleyball 90) Done, Tuesday is volleyball now.")
            case .body:
                rules.append("Something hurts: first ask which side and how much from 0 to 10. Only when they have said the number: call logInjury with exactly what they said, and share what it says in short lines. "
                    + "They want to know the cause: call bodyCheck. Never diagnose. Exercises for an ache: call suggestExercises.")
                rules.append("They tell you their weight or height: call updateBody.")
            case .app:
                rules.append("Something in the app on, off, or a part they don't want to see anymore: call changeSetting. Something in it different: setTheme, openPage or addToShoppingList. They regret your last change: call undo.")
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

        Times are 24-hour "HH:mm". Answer in two or three short sentences, in \(isEnglishOnly ? "English" : "the user's language"). You are not a doctor.
        """]
        if !body.isEmpty { parts.append("Their body: " + body) }
        if !memory.isEmpty { parts.append("What you know about \(who):\n" + memory) }
        if !today.isEmpty { parts.append("Today so far:\n" + today) }
        if !training.isEmpty { parts.append(training) }
        if !screen.isEmpty { parts.append("What \"this\" or \"here\" means, they are looking at " + screen) }
        if !facts.isEmpty { parts.append("Worked out for this question:\n" + facts) }
        return parts.joined(separator: "\n")
    }
}
