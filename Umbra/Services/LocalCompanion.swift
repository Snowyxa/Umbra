import Foundation
import os
import UmbraKit
#if canImport(MLXLLM)
import MLX
import MLXLMCommon

/// The Companion running on Umbra's own downloaded model (see `LocalModel`).
/// Its actions (`CompanionAI.Actions`) are offered as tools,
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
        let writesToolsAsText = model.variant.writesToolsAsText
        let started = Date()
        var reply = ""
        // A question or a remark may not change anything, whatever the model thinks (see `CoachGuard`).
        let isAnswer = CoachGuard.answersCoach(text, coachSaid: history.last(where: { !$0.fromUser })?.text)
        var refused: CoachGuard.Refusal?
        var changed = false
        do {
            // withError turns MLX errors into Swift errors instead of closing the app.
            try await withError {
                var next = text
                var role = Chat.Message.Role.user
                var hasReadWeb = false
                var before: [ToolCall] = []
                for round in 0...Self.mostToolRounds {
                    var calls: [ToolCall] = []
                    var written = ""
                    var isLow = false
                    for try await item in session.streamDetails(to: CoachText.withoutMarkers(next), role: role, images: [], videos: []) {
                        switch item {
                        case .chunk(let chunk):
                            reply += chunk
                            written += chunk
                            let shown = Self.clean(writesToolsAsText ? CoachToolText.visible(reply) : reply)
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
                    if writesToolsAsText {
                        calls = CoachToolText.calls(in: written).map { call in
                            let values: [String: JSONValue] = call.values.mapValues { .string($0) }
                            return ToolCall(function: .init(name: call.name, arguments: values))
                        }
                        reply = CoachToolText.visible(reply)
                    }
                    // The model has read these now. Leaving them in would add them again every round.
                    session.instructions = nil
                    session.tools = nil
                    // The same order again would get the same answer: small models can go round in circles.
                    if calls.isEmpty || calls == before || isLow || Task.isCancelled || round == Self.mostToolRounds { break }
                    before = calls
                    var results: [String] = []
                    for call in calls.prefix(4) {
                        if !isAnswer, let no = CoachGuard.refusal(call.function.name, message: text) {
                            refused = no
                            results.append(no.toolText)
                        } else {
                            if CoachGuard.changes(call.function.name) { changed = true }
                            results.append(await Self.run(call, actions: actions, afterWeb: hasReadWeb))
                        }
                    }
                    // From the next round on it has read text from the internet.
                    if calls.contains(where: { $0.function.name == "lookUp" }) { hasReadWeb = true }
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
        return CoachGuard.reply(refused: refused, changed: changed) ?? Self.clean(reply)
    }

    /// A general knowledge question (see `CoachFacts`): a short instruction, no tools, nothing about you.
    /// `LocalModel` has taken the extra training off for it.
    func answerGeneral(_ question: String, canLookUp: Bool, partial: @MainActor (String) -> Void) async throws -> String {
        guard let model, let container = model.container else { throw CancellationError() }
        Memory.clearCache()
        guard Int(os_proc_available_memory()) == 0 || UInt64(os_proc_available_memory()) > Self.lowestFreeBytes * 3 else {
            throw Problem.notEnoughMemory
        }
        AppLog.busy(AppLog.answering)
        defer {
            AppLog.notBusy()
            Memory.clearCache()
        }
        func ask(_ instructions: String, _ message: String, show: Bool) async throws -> String {
            let session = ChatSession(container, instructions: instructions,
                                      generateParameters: GenerateParameters(maxTokens: CoachBudget.answerTokens, maxKVSize: 2000,
                                                                             temperature: 0, prefillStepSize: 128),
                                      additionalContext: ["enable_thinking": false])
            var reply = ""
            try await withError {
                for try await item in session.streamDetails(to: CoachText.withoutMarkers(message), role: .user, images: [], videos: []) {
                    guard case .chunk(let chunk) = item else { continue }
                    reply += chunk
                    let shown = Self.clean(reply)
                    if show, !shown.isEmpty { await partial(shown) }
                    let free = UInt64(os_proc_available_memory())
                    if free > 0, free < Self.lowestFreeBytes { break }
                }
            }
            return Self.clean(reply)
        }
        if canLookUp, CoachFacts.wantsPage(question) {
            let title = try await ask(CoachFacts.titlePrompt, question, show: false)
                .prefix(while: { !$0.isNewline }).trimmingCharacters(in: CharacterSet(charactersIn: " .\""))
            if let page = await WebLookup.summary(for: String(title.prefix(80))), CoachFacts.matches(question, page: page) {
                let answer = try await ask(CoachFacts.prompt + CoachFacts.pageRule, question + "\n\nText from Wikipedia:\n" + page, show: false)
                if !CoachFacts.saysNotCovered(answer) { return answer }
            }
        }
        return try await ask(CoachFacts.prompt, question, show: true)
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

    private static let kinds = "sleep, nap, tennis, padel, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching, activity, or the name of another sport"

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
                Tool<Empty, String>(name: "editActivity", description: "Change the times, the kind or the trained muscles of an activity that already exists. Without 'at' it's the latest of that kind.",
                                    parameters: [.required("kind", type: .string, description: "Its kind now, or any"),
                                                 .optional("at", type: .string, description: "Its start time now, HH:mm"),
                                                 .optional("start", type: .string, description: "New start HH:mm"),
                                                 .optional("end", type: .string, description: "New end HH:mm"),
                                                 .optional("newKind", type: .string, description: "New kind")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "deleteActivity", description: "Delete an activity. Without 'at' it's the latest of that kind.",
                                    parameters: [.required("kind", type: .string, description: "Its kind, or any"),
                                                 .optional("at", type: .string, description: "Its start time, HH:mm")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "combineActivities", description: "Make one activity of several that were one session. Without times it's the latest group.",
                                    parameters: [.optional("kind", type: .string, description: "What it was, if the user said it"),
                                                 .optional("start", type: .string, description: "Start of the first one, HH:mm"),
                                                 .optional("end", type: .string, description: "End of the last one, HH:mm")]) { _ in "" }.schema
            ]
        case .sleep:
            return [
                Tool<Empty, String>(name: "setAlarm", description: "Set the band's wake-up alarm and turn it on.",
                                    parameters: [.required("hour", type: .int, description: "Hour, 0-23"),
                                                 .required("minute", type: .int, description: "Minute, 0-59")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setAlarmOn", description: "Turn the wake-up alarm on or off.",
                                    parameters: [.required("on", type: .bool, description: "true for on, false for off")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setSleepGoal", description: "Set tomorrow's sleep goal.",
                                    parameters: [.required("goal", type: .string, description: "peak (the most sleep), perform (normal) or getBy (the least)")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setAlarmStrength", description: "How hard the band buzzes for the alarm.",
                                    parameters: [.required("strength", type: .string, description: "light, standard, strong or maximum")]) { _ in "" }.schema
            ]
        case .training:
            return [
                Tool<Empty, String>(name: "planDay", description: "Set what the user does on a weekday in their usual week.",
                                    parameters: [.required("day", type: .string, description: "Weekday name, today or tomorrow"),
                                                 .required("sessions", type: .string, description: "Comma list: gym (their next gym day), gym lower, gym upper, gym full, prehab, calisthenic shoulders, calisthenic chest, calisthenic back, calisthenic legs, tennis power, tennis control, recovery, tennis 120, volleyball 90, stretch hips, rest")]) { _ in "" }.schema,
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
        case .app:
            return [
                Tool<Empty, String>(name: "changeSetting", description: "Turn a part of the app on or off. broadcast sends their heart rate to other devices, like a bike computer.",
                                    parameters: [.required("name", type: .string, description: "One of: \(AppSwitch.allCases.map(\.rawValue).joined(separator: ", "))"),
                                                 .required("on", type: .bool, description: "true for on, false for off")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "setTheme", description: "Change the colours of the app.",
                                    parameters: [.required("name", type: .string, description: "umbra (dark blue), sakura (pink), matcha (green), eclipse (black), pearl (light), or a theme they made")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "openPage", description: "Open a page for the user.",
                                    parameters: [.required("page", type: .string, description: "\(CoachPage.allCases.map(\.rawValue).joined(separator: ", "))")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "addToShoppingList", description: "Put things on the shopping list.",
                                    parameters: [.required("items", type: .string, description: "Comma list of exactly what they named, e.g. bread, apples")]) { _ in "" }.schema,
                Tool<Empty, String>(name: "undo", description: "Put back the last thing you changed.",
                                    parameters: []) { _ in "" }.schema
            ]
        }
    }

    private struct Empty: Codable {}

    private static func run(_ call: ToolCall, actions: CompanionAI.Actions, afterWeb: Bool) async -> String {
        guard CoachSafety.allows(call.function.name, afterReadingWeb: afterWeb) else { return CoachSafety.refusal }
        let args = call.function.arguments
        func int(_ key: String) -> Int? {
            switch args[key] {
            case .int(let value)?: return value
            case .double(let value)?: return Int(exactly: value.rounded(.towardZero))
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
        func bool(_ key: String) -> Bool? {
            switch args[key] {
            case .bool(let value)?: return value
            case .string(let value)?: return ["true": true, "on": true, "false": false, "off": false][value.lowercased()]
            default: return nil
            }
        }
        func clock(_ key: String) -> ClockTime? {
            guard let text = string(key) else { return nil }
            let parts = text.split(separator: ":").compactMap { Int($0) }
            guard parts.count == 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
            return ClockTime(hour: parts[0], minute: parts[1], isExact: true)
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
                guard let hour = int("hour"), let minute = int("minute"), (0...23).contains(hour), (0...59).contains(minute) else { return "Need hour and minute." }
                return actions.setAlarm(hour, minute)
            case "setAlarmOn":
                guard let on = bool("on") else { return "Need on: true or false." }
                return actions.setAlarmOn(on)
            case "setAlarmStrength":
                guard let strength = AlarmProtocol.Strength(rawValue: string("strength")?.lowercased() ?? "") else {
                    return "Strength must be light, standard, strong or maximum."
                }
                return actions.carryOut(.alarmStrength(strength))
            case "setSleepGoal":
                let goal: SleepGoal
                switch string("goal")?.lowercased() {
                case "peak"?: goal = .peak
                case "getby"?, "get by"?: goal = .getBy
                default: goal = .perform
                }
                return actions.setGoal(goal)
            case "logActivity":
                let minutes = int("minutes").flatMap { (1...1440).contains($0) ? $0 : nil }
                return actions.draftActivity(kind("kind"), clock("start"), clock("end"), minutes)
            case "editActivity":
                return actions.editActivity(kind("kind"), clock("at"), clock("start"), clock("end"), kind("newKind"))
            case "deleteActivity":
                return actions.deleteActivity(kind("kind"), clock("at"))
            case "combineActivities":
                let said = kind("kind")
                return actions.carryOut(.combine(CombineRequest(kind: said == .activity ? nil : said, start: clock("start"), end: clock("end"))))
            case "changeSetting":
                guard let found = AppSwitch.find(in: string("name") ?? ""), let on = bool("on") else {
                    return "NOT DONE. That can't be changed from here. It may be in Profile, under Settings."
                }
                return actions.carryOut(.turn(found, on: on))
            case "setTheme":
                return actions.carryOut(.theme(string("name") ?? ""))
            case "openPage":
                guard let page = CoachPage.find(in: string("page") ?? "") else { return "NOT DONE. Pages: home, health, training, kitchen, yesterday." }
                return actions.carryOut(.open(page))
            case "addToShoppingList":
                return actions.addToShopping(string("items") ?? "")
            case "undo":
                return actions.carryOut(.undo)
            case "rememberFact":
                return actions.remember(string("category") ?? "life", string("fact") ?? "")
            case "suggestExercises":
                return actions.suggestExercises(string("topic") ?? "")
            case "updateBody":
                return actions.updateBody(double("weightKg"), double("heightCm"))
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
    func answerGeneral(_ question: String, canLookUp: Bool, partial: @MainActor (String) -> Void) async throws -> String {
        throw CancellationError()
    }
}
#endif
