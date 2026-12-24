import Foundation
import os
import UmbraKit
#if canImport(MLXLLM)
import MLX
import MLXLMCommon

/// The Companion running on Umbra's own downloaded model (see `LocalModel`).
/// It uses the same actions as Apple's model (`CompanionAI.Actions`), offered as tools,
/// so it can change things in the app: alarm, sleep goal, activities.
@MainActor
final class LocalCompanion {
    /// Why there is no answer. Both are normal, not crashes.
    enum Problem: Error { case notEnoughMemory }

    /// An earlier message in this chat.
    struct Line {
        let fromUser: Bool
        let text: String
    }

    private let actions: CompanionAI.Actions
    private weak var model: LocalModel?

    /// After this many rounds of tools the answer has to be there: small models can keep calling tools forever.
    private static let mostToolRounds = 3
    /// Below this the answer stops where it is, before iOS closes the app.
    private static let lowestFreeBytes: UInt64 = 100_000_000

    init(model: LocalModel, actions: CompanionAI.Actions) {
        self.model = model
        self.actions = actions
    }

    /// Answers, calling `partial` with the text so far while it's being written.
    ///
    /// Every answer starts with a clean memory: the instructions, the last few messages and the question.
    /// Keeping one long conversation made the engine add all instructions and tools again for every message
    /// and every tool, until iOS closed the app.
    func respond(to text: String, instructions: @MainActor ([CoachTopic]) -> String, history: [Line], topics: [CoachTopic], canLookUp: Bool,
                 partial: @MainActor (String) -> Void) async throws -> String {
        guard let model, let container = model.container else { throw CancellationError() }
        Memory.clearCache()
        let budget = CoachBudget(freeBytes: Int(os_proc_available_memory()), bytesPerToken: model.variant.bytesPerToken)
        // Little memory left: bring fewer subjects (the least likely one goes first) before giving up.
        var topics = topics
        var rules = instructions(topics)
        func fixedTokens() -> Int { CoachBudget.fixedTokens(instructions: rules, question: text, topics: topics) }
        while topics.count > 1, budget.messagesThatFit(fixedTokens: fixedTokens(), history: []) == nil {
            topics.removeLast()
            rules = instructions(topics)
        }
        let fixed = fixedTokens()
        guard let fits = budget.messagesThatFit(fixedTokens: fixed, history: history.map(\.text)) else {
            AppLog.error("Not enough memory to answer: about \(fixed) tokens to read, room for \(budget.contextTokens), free \(AppLog.freeMemory)", "ai")
            throw Problem.notEnoughMemory
        }
        let earlier = history.suffix(fits).map { $0.fromUser ? Chat.Message.user($0.text) : Chat.Message.assistant($0.text) }

        AppLog.info("Answering with \(model.variant.displayName): about \(fixed) tokens, \(fits) earlier messages, room for \(budget.contextTokens), free memory \(AppLog.freeMemory)", "ai")
        AppLog.busy(AppLog.answering)
        defer {
            AppLog.notBusy()
            Memory.clearCache()
        }
        let session = ChatSession(
            container,
            instructions: rules,
            history: earlier,
            // maxKVSize is a hard limit on what one answer can keep in memory. Reading the question in small
            // steps (128) keeps the peak low.
            generateParameters: GenerateParameters(maxTokens: CoachBudget.answerTokens, maxKVSize: budget.contextTokens,
                                                   temperature: 0.3, prefillStepSize: 128),
            // Answer straight away: no long "thinking" before the reply.
            additionalContext: ["enable_thinking": false],
            tools: Self.tools(for: topics, canLookUp: canLookUp)
        )
        let actions = self.actions
        let started = Date()
        var reply = ""
        do {
            // withError turns MLX errors into Swift errors instead of closing the app.
            try await withError {
                var next = text
                var role = Chat.Message.Role.user
                for round in 0...Self.mostToolRounds {
                    var calls: [ToolCall] = []
                    var isLow = false
                    for try await item in session.streamDetails(to: next, role: role, images: [], videos: []) {
                        switch item {
                        case .chunk(let chunk):
                            reply += chunk
                            let shown = Self.clean(reply)
                            if !shown.isEmpty { await partial(shown) }
                        case .toolCall(let call):
                            calls.append(call)
                        case .info(let info):
                            AppLog.info("Round \(round + 1): read \(info.promptTokenCount) tokens, wrote \(info.generationTokenCount), free memory \(AppLog.freeMemory)", "ai")
                        }
                        let free = UInt64(os_proc_available_memory())
                        if free > 0, free < Self.lowestFreeBytes {
                            AppLog.error("Stopped early: only \(AppLog.freeMemory) free", "ai")
                            isLow = true
                            break
                        }
                    }
                    // The model has read these now. Leaving them in would add them again every round.
                    session.instructions = nil
                    session.tools = nil
                    if calls.isEmpty || isLow || Task.isCancelled || round == Self.mostToolRounds { break }
                    var results: [String] = []
                    for call in calls.prefix(4) { results.append(await Self.run(call, actions: actions)) }
                    next = String(results.joined(separator: "\n").prefix(CoachBudget.toolResultTokens * 3))
                    role = .tool
                    if !reply.isEmpty { reply += "\n" }
                }
            }
        } catch {
            AppLog.error("Answer failed after \(reply.count) characters: \(error.localizedDescription)", "ai")
            throw error
        }
        AppLog.info(String(format: "Answered in %.1f s (%d characters), free memory %@", Date().timeIntervalSince(started), reply.count, AppLog.freeMemory), "ai")
        return Self.clean(reply)
    }

    /// Removes any leftover thinking tags the model might print.
    static func clean(_ text: String) -> String {
        var result = text
        while let open = result.range(of: "<think>") {
            if let close = result.range(of: "</think>", range: open.upperBound..<result.endIndex) {
                result.removeSubrange(open.lowerBound..<close.upperBound)
            } else {
                result.removeSubrange(open.lowerBound..<result.endIndex)
            }
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Tools

    private static let kinds = "sleep, nap, tennis, padel, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity"

    /// The tools for what the message is about. Today's numbers and training are already in the instructions,
    /// so there is no tool for those.
    private static func tools(for topics: [CoachTopic], canLookUp: Bool) -> [ToolSpec] {
        var list: [ToolSpec] = [
            Tool<Empty, String>(name: "rememberFact", description: "Remember something lasting the user told you about themselves.",
                                parameters: [.required("category", type: .string, description: "goals, training, schedule, body, sleep, coaching or life"),
                                             .required("fact", type: .string, description: "The fact in one short sentence, e.g. 'Plays tennis on weekends'")]) { _ in "" }.schema
        ]
        if canLookUp {
            list.append(
                Tool<Empty, String>(name: "lookUp", description: "Look a fact up online (Wikipedia).",
                                    parameters: [.required("query", type: .string, description: "A few search words")]) { _ in "" }.schema
            )
        }
        for topic in topics { list += tools(about: topic) }
        return list
    }

    private static func tools(about topic: CoachTopic) -> [ToolSpec] {
        switch topic {
        case .log:
            return [
                Tool<Empty, String>(name: "logActivity", description: "Log a workout, sport, nap or sleep the user did. Call it as soon as they mention one, even without times.",
                                    parameters: [.required("kind", type: .string, description: "One of: \(kinds)"),
                                                 .optional("start", type: .string, description: "Start time HH:mm, only if the user said it"),
                                                 .optional("end", type: .string, description: "End time HH:mm, only if the user said it"),
                                                 .optional("minutes", type: .int, description: "Length in minutes, only if the user said it")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "editActivity", description: "Change the start and end time of the most recent activity of a kind.",
                                    parameters: [.required("kind", type: .string, description: "One of: \(kinds), or any"),
                                                 .required("start", type: .string, description: "New start, 24-hour HH:mm"),
                                                 .required("end", type: .string, description: "New end, 24-hour HH:mm")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "deleteActivity", description: "Delete the most recent activity of a kind.",
                                    parameters: [.required("kind", type: .string, description: "One of: \(kinds), or any")]) { _ in "" }.schema
            ]
        case .sleep:
            return [
                Tool<Empty, String>(name: "setAlarm", description: "Set the band's wake-up alarm and turn it on.",
                                    parameters: [.required("hour", type: .int, description: "Hour, 0-23"),
                                                 .required("minute", type: .int, description: "Minute, 0-59")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setAlarmOn", description: "Turn the wake-up alarm on or off.",
                                    parameters: [.required("on", type: .bool, description: "true for on, false for off")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setSleepGoal", description: "Set tomorrow's sleep goal.",
                                    parameters: [.required("goal", type: .string, description: "peak, perform or getBy")]) { _ in "" }.schema
            ]
        case .training:
            return [
                Tool<Empty, String>(name: "planDay", description: "Set what the user does on a weekday in their usual week.",
                                    parameters: [.required("day", type: .string, description: "Weekday name, today or tomorrow"),
                                                 .required("sessions", type: .string, description: "Comma list: gym lower, gym upper, gym full, prehab, tennis 120, volleyball 90, stretch hips, rest")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "findTraining", description: "Athletic exercises and stretch routines from Umbra's library for a goal, sport or body part.",
                                    parameters: [.required("topic", type: .string, description: "e.g. jump higher, faster serve, speed, strength, tennis elbow, tight hips, shoulder")]) { _ in "" }.schema
            ]
        case .body:
            return [
                Tool<Empty, String>(name: "logInjury", description: "Save where it hurts and how much. Training is adjusted around it.",
                                    parameters: [.required("area", type: .string, description: "knee, wrist, elbow, shoulder, neck, lower back, hip, groin, hamstring, calf or ankle"),
                                                 .required("pain", type: .int, description: "0 to 10, as the user said it"),
                                                 .optional("side", type: .string, description: "left, right or both")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "bodyCheck", description: "Open the guided check that helps find the cause of pain.",
                                    parameters: [.required("area", type: .string, description: "knee, wrist, elbow, shoulder, ankle or lower back")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "suggestExercises", description: "Exercises for an ache or a training goal, from Umbra's library.",
                                    parameters: [.required("topic", type: .string, description: "Body part or goal: \(ExerciseLibrary.topics)")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "updateBody", description: "Save the user's weight and/or height.",
                                    parameters: [.optional("weightKg", type: .double, description: "Weight in kg"),
                                                 .optional("heightCm", type: .double, description: "Height in cm")]) { _ in "" }.schema
            ]
        }
    }

    private struct Empty: Codable {}

    private static func run(_ call: ToolCall, actions: CompanionAI.Actions) async -> String {
        let args = call.function.arguments
        func int(_ key: String) -> Int? {
            switch args[key] {
            case .int(let value)?: return value
            case .double(let value)?: return Int(value)
            case .string(let value)?: return Int(value)
            default: return nil
            }
        }
        func double(_ key: String) -> Double? {
            switch args[key] {
            case .double(let value)?: return value
            case .int(let value)?: return Double(value)
            case .string(let value)?: return Double(value.replacingOccurrences(of: ",", with: "."))
            default: return nil
            }
        }
        func string(_ key: String) -> String? {
            if case .string(let value)? = args[key] { return value }
            return nil
        }
        func clock(_ key: String) -> (Int, Int)? {
            guard let text = string(key) else { return nil }
            let parts = text.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
            return (parts[0], parts[1])
        }
        func kind(_ key: String) -> ActivitySummary.Kind? {
            guard let text = string(key)?.lowercased(), text != "any" else { return nil }
            return ActivitySummary.Kind(rawValue: text) ?? ActivitySummary.Kind.find(in: text)
        }

        if call.function.name == "lookUp" {
            return await actions.lookUp(string("query") ?? "")
        }
        return await MainActor.run {
            switch call.function.name {
            case "setAlarm":
                guard let hour = int("hour"), let minute = int("minute") else { return "Need hour and minute." }
                return actions.setAlarm(hour, minute)
            case "setAlarmOn":
                if case .bool(let on)? = args["on"] { return actions.setAlarmOn(on) }
                return "Need on: true or false."
            case "setSleepGoal":
                let goal: SleepGoal
                switch string("goal")?.lowercased() {
                case "peak"?: goal = .peak
                case "getby"?, "get by"?: goal = .getBy
                default: goal = .perform
                }
                return actions.setGoal(goal)
            case "logActivity":
                let start = clock("start").map { ClockTime(hour: $0.0, minute: $0.1, isExact: true) }
                let end = clock("end").map { ClockTime(hour: $0.0, minute: $0.1, isExact: true) }
                let minutes = int("minutes").flatMap { (1...1440).contains($0) ? $0 : nil }
                return actions.draftActivity(kind("kind"), start, end, minutes)
            case "editActivity":
                guard let start = clock("start"), let end = clock("end") else { return "Times must be HH:mm." }
                return actions.editActivity(kind("kind"), start.0, start.1, end.0, end.1)
            case "deleteActivity":
                return actions.deleteActivity(kind("kind"))
            case "rememberFact":
                return actions.remember(string("category") ?? "life", string("fact") ?? "")
            case "getToday":
                return actions.today()
            case "suggestExercises":
                return actions.suggestExercises(string("topic") ?? "")
            case "updateBody":
                return actions.updateBody(double("weightKg"), double("heightCm"))
            case "getTraining":
                return actions.training()
            case "planDay":
                return actions.planDay(string("day") ?? "", string("sessions") ?? "")
            case "findTraining":
                return actions.findTraining(string("topic") ?? "")
            case "logInjury":
                return actions.logInjury(string("area") ?? "", string("side") ?? "", int("pain"))
            case "bodyCheck":
                return actions.bodyCheck(string("area") ?? "")
            default:
                return "Unknown tool."
            }
        }
    }
}
#else
/// UI tests build without the AI engine; the Coach's built-in parser answers there.
@MainActor
final class LocalCompanion {
    init(model: LocalModel, actions: CompanionAI.Actions) {}
    enum Problem: Error { case notEnoughMemory }
    struct Line {
        let fromUser: Bool
        let text: String
    }
    func respond(to text: String, instructions: @MainActor ([CoachTopic]) -> String, history: [Line], topics: [CoachTopic], canLookUp: Bool, partial: @MainActor (String) -> Void) async throws -> String {
        throw CancellationError()
    }
}
#endif
