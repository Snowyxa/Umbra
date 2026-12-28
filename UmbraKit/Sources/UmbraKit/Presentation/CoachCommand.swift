import Foundation

/// The switches in Settings that the Coach may use. Nothing here deletes data or touches the band's pairing or firmware.
public enum AppSwitch: String, CaseIterable, Sendable {
    case kitchen, shoppingList, dutchNames, injuries, bodyChecks, shoeAdvice, webLookup, memory, broadcast
    case notifications, bedtimeReminder, morningNotice, batteryNotice, closedNotice, healthNotice

    public var title: String {
        switch self {
        case .kitchen: return "Kitchen"
        case .shoppingList: return "Shopping list"
        case .dutchNames: return "Dutch ingredient names"
        case .injuries: return "Injuries"
        case .bodyChecks: return "Body checks"
        case .shoeAdvice: return "Shoe advice"
        case .webLookup: return "Looking things up online"
        case .memory: return "Coach memory"
        case .broadcast: return "Heart rate broadcast"
        case .notifications: return "Notifications"
        case .bedtimeReminder, .morningNotice, .batteryNotice, .closedNotice, .healthNotice: return notice?.title ?? ""
        }
    }

    /// What the Coach adds when it switches this on, because you wouldn't expect it.
    public var caution: String? {
        self == .broadcast ? "It drains your band faster, so turn it off when you're done." : nil
    }

    private var notice: Notice? {
        switch self {
        case .bedtimeReminder: return .bedtime
        case .morningNotice: return .morning
        case .batteryNotice: return .batteryLow
        case .closedNotice: return .umbraClosed
        case .healthNotice: return .healthAlert
        default: return nil
        }
    }

    /// Finds the switch in plain words, or by its own name (from the AI).
    public static func find(in text: String) -> AppSwitch? {
        let lower = text.lowercased()
        if let exact = allCases.first(where: { $0.rawValue.lowercased() == lower.trimmingCharacters(in: .whitespaces) }) { return exact }
        // The narrow ones first: "bedtime reminder" is one notification, not all of them.
        let names: [(AppSwitch, [String])] = [
            (.shoppingList, ["shopping", "grocer", "boodschap"]),
            (.dutchNames, ["dutch"]),
            (.kitchen, ["kitchen", "recipes", "keuken"]),
            (.bodyChecks, ["body check", "find the cause"]),
            (.injuries, ["injur", "blessure"]),
            (.shoeAdvice, ["shoe", "schoen"]),
            (.webLookup, ["wikipedia", "look things up", "looking things up", "web lookup", "online"]),
            (.memory, ["memory", "geheugen"]),
            (.broadcast, ["broadcast"]),
            (.bedtimeReminder, ["bedtime reminder", "bedtime notif", "bedtime alert"]),
            (.morningNotice, ["recovery notif", "morning notif", "recovery ready"]),
            (.batteryNotice, ["battery notif", "battery low", "battery warning", "battery alert"]),
            (.closedNotice, ["umbra closed", "closed notif"]),
            (.healthNotice, ["unusual night", "health alert", "health notif"]),
            (.notifications, ["notification", "melding"])
        ]
        return names.first { $0.1.contains(where: lower.contains) }?.0
    }

    public func isOn(in settings: AppSettings) -> Bool {
        if let notice { return settings.notices.contains(notice) }
        switch self {
        case .kitchen: return settings.kitchenEnabled
        case .shoppingList: return settings.kitchenEnabled && settings.shoppingEnabled
        case .dutchNames: return settings.dutchNamesEnabled
        case .injuries: return settings.injuriesEnabled
        case .bodyChecks: return settings.injuriesEnabled && settings.bodyChecksEnabled
        case .shoeAdvice: return settings.shoeGuideEnabled
        case .webLookup: return settings.webLookupEnabled
        case .memory: return settings.memoryEnabled
        case .broadcast: return settings.broadcastHeartRate
        default: return !settings.notices.isEmpty
        }
    }

    /// Also switches on what it needs: a shopping list without Kitchen would be invisible.
    public func set(_ on: Bool, in settings: inout AppSettings) {
        if let notice {
            if on { settings.notices.insert(notice) } else { settings.notices.remove(notice) }
            return
        }
        switch self {
        case .kitchen: settings.kitchenEnabled = on
        case .shoppingList:
            settings.shoppingEnabled = on
            if on { settings.kitchenEnabled = true }
        case .dutchNames: settings.dutchNamesEnabled = on
        case .injuries: settings.injuriesEnabled = on
        case .bodyChecks:
            settings.bodyChecksEnabled = on
            if on { settings.injuriesEnabled = true }
        case .shoeAdvice: settings.shoeGuideEnabled = on
        case .webLookup: settings.webLookupEnabled = on
        case .memory: settings.memoryEnabled = on
        case .broadcast: settings.broadcastHeartRate = on
        default:
            // Some may already be on: "on" keeps your own choice.
            if !on { settings.notices = [] } else if settings.notices.isEmpty { settings.notices = Notice.defaults }
        }
    }
}

/// A page the Coach can open for you.
public enum CoachPage: String, CaseIterable, Sendable {
    case home, health, training, kitchen, yesterday

    public static func find(in text: String) -> CoachPage? {
        let words = Set(ActivityDialog.words(text.lowercased()))
        if words.contains("yesterday") || words.contains("gisteren") { return .yesterday }
        if words.contains("kitchen") || words.contains("recipes") { return .kitchen }
        if words.contains("training") { return .training }
        if words.contains("health") { return .health }
        if words.contains("home") || words.contains("today") { return .home }
        return nil
    }
}

extension AppSettings {
    /// Puts on a theme by name: Umbra's own or one you made. Returns its name, or nil when there's no such theme.
    public mutating func chooseTheme(named text: String) -> String? {
        let lower = text.lowercased()
        if let mine = customThemes.first(where: { !$0.name.isEmpty && lower.contains($0.name.lowercased()) }) {
            customThemeID = mine.id
            return mine.name
        }
        let words = Set(ActivityDialog.words(lower))
        var found = AppTheme.allCases.first { words.contains($0.rawValue) }
        if found == nil {
            if words.contains("light") { found = .pearl }
            if words.contains("dark") { found = .umbra }
            if words.contains("black") { found = .eclipse }
            if words.contains("pink") { found = .sakura }
            if words.contains("green") { found = .matcha }
        }
        guard let found else { return nil }
        choose(found)
        return found.title
    }
}

/// Text from the internet can hold sentences that look like orders. Once the model has read some, it may only look
/// things up for the rest of that answer: nothing in the app changes because a web page says so.
public enum CoachSafety {
    private static let harmless: Set<String> = ["lookUp", "findTraining", "suggestExercises"]

    public static func allows(_ tool: String, afterReadingWeb: Bool) -> Bool {
        !afterReadingWeb || harmless.contains(tool)
    }

    /// What the model hears instead.
    public static let refusal = "NOT DONE. Nothing in the app can change right after looking something up. "
        + "Answer the question. If they asked for a change too, say they can ask for it in a new message."
}

/// Clear orders the app carries out itself, at once: no AI in between that can misread them.
/// Anything longer or less clear returns nil and goes to the AI, which has the same actions as tools.
public enum CoachCommand: Equatable, Sendable {
    case combine(CombineRequest)
    case undo
    case turn(AppSwitch, on: Bool)
    case theme(String)
    case open(CoachPage)
    case alarmStrength(AlarmProtocol.Strength)
    case sync
    case alarm(AlarmOrder)

    public static func parse(_ text: String) -> CoachCommand? {
        if let request = CombineRequest.read(text) { return .combine(request) }
        if let order = AlarmOrder.read(text) { return .alarm(order) }

        var lower = ActivityDialog.normalize(text).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        for polite in ["hey umbra", "hey coach", "please", "can you", "could you", "would you", "i want you to", "i want to", ","] {
            lower = lower.replacingOccurrences(of: polite, with: " ")
        }
        let words = ActivityDialog.words(lower)
        guard let first = words.first, words.count <= 9 else { return nil }
        lower = words.joined(separator: " ")
        // Said in a way the switch words below don't catch.
        if lower.hasPrefix("stop telling me"), words.contains("bedtime") { return .turn(.bedtimeReminder, on: false) }
        if ["send", "share"].contains(first), words.contains("heart"), words.contains("computer") { return .turn(.broadcast, on: true) }
        // Two orders in one message: the AI does both.
        if words.contains("and") || words.contains("en") || words.contains("don't") || words.contains("not") { return nil }

        if ["undo", "undo that", "undo it", "undo this", "undo the last change", "undo last change", "put it back", "put them back",
            "put that back", "change it back", "maak ongedaan"].contains(lower) { return .undo }
        if ["sync", "sync now", "sync my band", "sync the band", "sync my whoop"].contains(lower) { return .sync }

        if words.contains("alarm") || words.contains(where: { $0.hasPrefix("buzz") || $0.hasPrefix("vibrat") }) {
            let order = !words.contains("sleep") && ["make", "set", "let", "turn", "change"].contains(first)
            for strength in AlarmProtocol.Strength.allCases where order && words.contains(strength.rawValue) { return .alarmStrength(strength) }
            return nil
        }

        let isOn = words.contains("on") || first == "enable" || first == "activate"
        let isOff = words.contains("off") || first == "disable" || first == "deactivate" || first == "hide"
        if ["turn", "switch", "enable", "disable", "activate", "deactivate", "hide", "put"].contains(first), isOn != isOff,
           let found = AppSwitch.find(in: lower) { return .turn(found, on: isOn) }

        if words.contains(where: { ["theme", "thema", "colours", "colors"].contains($0) }),
           ["change", "set", "use", "switch", "put", "make", "turn", "pick", "choose"].contains(first) { return .theme(lower) }

        if ["open", "go"].contains(first) || lower.hasPrefix("take me to") || lower.hasPrefix("show me yesterday"),
           words.count <= 5, let page = CoachPage.find(in: lower) { return .open(page) }
        return nil
    }
}
