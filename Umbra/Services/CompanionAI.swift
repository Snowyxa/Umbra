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
        var editActivity: @MainActor @Sendable (ActivitySummary.Kind?, Int, Int, Int, Int) -> String
        var deleteActivity: @MainActor @Sendable (ActivitySummary.Kind?) -> String
        var today: @MainActor @Sendable () -> String
        var remember: @MainActor @Sendable (String, String) -> String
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

    /// The model's standing instructions, with today's context.
    static func instructions(name: String, now: Date, calendar: Calendar, memory: String = "", today: String = "") -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d MMMM yyyy, HH:mm"
        let who = name.trimmingCharacters(in: .whitespaces).isEmpty ? "the user" : name
        return """
        You are Umbra's Coach, a calm, brief coach inside a fitness app that reads a WHOOP band. You talk to \(who).
        It is now \(formatter.string(from: now)).
        Use the tools to change things in the app. Never claim you changed something without calling a tool.

        Your rules:
        1. Only call logActivity when the user has told you BOTH when it started AND when it ended (or how long it took). \
        Never invent a time. If something is missing, ask for it in one short question and call no tool.
        2. If the kind is unclear ("I worked out"), ask: weights, running or something else? "Gym" or "lifting" means weightlifting.
        3. If they give a start and a length, work out the end yourself.
        4. Only call editActivity when the user asks to change an activity that is already logged.
        5. After a tool, say what you did and on which day (the tool result tells you). If a tool says NOT DONE, ask its question.
        6. For questions about sleep, recovery, strain, HRV or activities, call getToday first, then answer from it.
        7. When the user tells you something lasting about themselves (a goal, their training week, an injury), call rememberFact.
        8. Give feedback like a good coach: compare with their own normal, give one reason, end with one thing to do.

        Examples:
        User: I had a workout yesterday in the gym
        Coach: Nice! What time did you start, and how long did it last?
        User: around 5 pm, for 2 hours
        Coach: (calls logActivity kind=weightlifting start=17:00 end=19:00) Added weightlifting yesterday, 17:00–19:00. Good session?
        User: I played tennis this morning
        Coach: Love it. What time did you start and finish?
        User: How did I sleep?
        Coach: (calls getToday) 6:40 of the 7:50 you needed, a bit under your usual. Aim to be in bed by 23:00 tonight.

        Times are 24-hour "HH:mm". Answer in two or three short sentences, in the user's language. You are not a doctor.
        \(memory.isEmpty ? "" : "What you know about \(who):\n" + memory)
        \(today.isEmpty ? "" : "Today so far:\n" + today)
        """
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
        @Guide(description: "What it was. One of: sleep, nap, tennis, padel, weightlifting, running, walking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity")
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
    let action: @MainActor @Sendable (ActivitySummary.Kind?, Int, Int, Int, Int) -> String

    @Generable
    struct Arguments {
        @Guide(description: "Which activity: one of sleep, nap, tennis, padel, weightlifting, running, walking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity, or any for the most recent")
        var kind: String
        @Guide(description: "New start time, 24-hour HH:mm")
        var start: String
        @Guide(description: "New end time, 24-hour HH:mm")
        var end: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard let start = clock(arguments.start), let end = clock(arguments.end) else { return "Times must be HH:mm." }
        let which = arguments.kind.lowercased() == "any" ? nil : kind(arguments.kind)
        return await action(which, start.0, start.1, end.0, end.1)
    }
}

@available(iOS 26.0, *)
private struct DeleteActivityTool: Tool {
    let name = "deleteActivity"
    let description = "Deletes the most recent activity of a kind (today or last night)."
    let action: @MainActor @Sendable (ActivitySummary.Kind?) -> String

    @Generable
    struct Arguments {
        @Guide(description: "Which activity: one of sleep, nap, tennis, padel, weightlifting, running, walking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity, or any for the most recent")
        var kind: String
    }

    func call(arguments: Arguments) async throws -> String {
        await action(arguments.kind.lowercased() == "any" ? nil : kind(arguments.kind))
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
