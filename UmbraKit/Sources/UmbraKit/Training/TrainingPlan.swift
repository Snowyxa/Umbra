import Foundation

/// What a planned session is.
public enum SessionKind: String, Codable, CaseIterable, Sendable {
    case gym, tennis, volleyball, mobility, rest

    public var title: String {
        switch self {
        case .gym: return "Gym"
        case .tennis: return "Tennis"
        case .volleyball: return "Volleyball"
        case .mobility: return "Stretch & mobility"
        case .rest: return "Rest"
        }
    }

    public var symbol: String {
        switch self {
        case .gym: return "dumbbell"
        case .tennis: return "figure.tennis"
        case .volleyball: return "figure.volleyball"
        case .mobility: return "figure.flexibility"
        case .rest: return "moon.zzz"
        }
    }

    /// The activity it becomes in your day when you finish it.
    public var activityKind: ActivitySummary.Kind? {
        switch self {
        case .gym: return .weightlifting
        case .tennis: return .tennis
        case .volleyball: return .volleyball
        case .mobility: return .stretching
        case .rest: return nil
        }
    }
}

public struct PlannedSession: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var kind: SessionKind
    /// For gym: which guided workout, nil = your next gym day. For mobility: which stretch routine.
    public var workoutID: String?
    public var routineID: String?
    public var minutes: Int

    public init(id: String = UUID().uuidString, kind: SessionKind, workoutID: String? = nil, routineID: String? = nil, minutes: Int? = nil) {
        self.id = id
        self.kind = kind
        self.workoutID = workoutID
        self.routineID = routineID
        let workoutMinutes = workoutID.flatMap(TrainingLibrary.workout)?.minutes
        let routineMinutes = routineID.flatMap(StretchLibrary.routine).map { max(5, $0.totalSeconds / 60) }
        self.minutes = minutes ?? workoutMinutes ?? routineMinutes ?? (kind == .rest ? 0 : 90)
    }

    public var workout: Workout? { workoutID.flatMap(TrainingLibrary.workout) }
    public var routine: StretchRoutine? { routineID.flatMap(StretchLibrary.routine) }

    public var title: String {
        if let workout { return workout.title }
        if let routine { return routine.title }
        return kind.title
    }
}

/// Your usual week. Weekday 1 = Monday … 7 = Sunday.
public struct WeekPlan: Codable, Equatable, Sendable {
    public var days: [Int: [PlannedSession]]

    public init(days: [Int: [PlannedSession]]) {
        self.days = days
    }

    public func sessions(on weekday: Int) -> [PlannedSession] { days[weekday] ?? [] }

    /// Nothing planned yet: new installs start here, so the week is yours to fill in.
    public static let empty = WeekPlan(days: [:])

    /// True when no day has anything on it (rest days count as planned).
    public var isEmpty: Bool { (1...7).allSatisfy { sessions(on: $0).isEmpty } }

    /// A suggestion you can start from: gym Monday and Wednesday, tennis Friday to Sunday, mobility in between.
    public static let starter = WeekPlan(days: [
        1: [PlannedSession(id: "mon-gym", kind: .gym, workoutID: "lower-power")],
        2: [PlannedSession(id: "tue-mobility", kind: .mobility, routineID: "hips")],
        3: [PlannedSession(id: "wed-gym", kind: .gym, workoutID: "upper-shoulders")],
        4: [PlannedSession(id: "thu-rest", kind: .rest)],
        5: [PlannedSession(id: "fri-tennis", kind: .tennis, minutes: 120)],
        6: [PlannedSession(id: "sat-tennis", kind: .tennis, minutes: 120)],
        7: [PlannedSession(id: "sun-tennis", kind: .tennis, minutes: 120)]
    ])

    /// 1 = Monday … 7 = Sunday, whatever the calendar's first weekday.
    public static func weekday(of date: Date, calendar: Calendar) -> Int {
        let sundayFirst = calendar.component(.weekday, from: date)
        return sundayFirst == 1 ? 7 : sundayFirst - 1
    }

    public static let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    public static func name(_ weekday: Int) -> String { dayNames[(max(1, min(7, weekday))) - 1] }

    /// Reads "monday", "mon", "maandag", "today", "tomorrow" into 1…7.
    public static func weekday(from text: String, today: Int) -> Int? {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        if lower.contains("today") || lower.contains("vandaag") { return today }
        if lower.contains("tomorrow") || lower.contains("morgen") { return today % 7 + 1 }
        let dutch = ["maandag", "dinsdag", "woensdag", "donderdag", "vrijdag", "zaterdag", "zondag"]
        let words = lower.split { !$0.isLetter }.map(String.init)
        for word in words where word.count >= 2 {
            if let index = dayNames.firstIndex(where: { $0.lowercased().hasPrefix(word) && word.count >= 3 || word.hasPrefix($0.lowercased()) }) {
                return index + 1
            }
            if let index = dutch.firstIndex(where: { $0.hasPrefix(word) && word.count >= 3 || word.hasPrefix($0) }) {
                return index + 1
            }
        }
        return nil
    }

    /// One line per day, for the Coach.
    public var text: String {
        (1...7).map { day in
            let sessions = self.sessions(on: day)
            let list = sessions.isEmpty ? "nothing planned" : sessions.map(\.title).joined(separator: " + ")
            return "\(Self.name(day)): \(list)"
        }.joined(separator: "\n")
    }

    /// Turns words into sessions: "gym lower", "tennis", "volleyball 90", "stretch hips", "rest".
    public static func sessions(from text: String) -> [PlannedSession] {
        text.lowercased()
            .components(separatedBy: CharacterSet(charactersIn: ",+&/"))
            .flatMap { $0.components(separatedBy: " and ") }
            .compactMap { part -> PlannedSession? in
                let words = part.trimmingCharacters(in: .whitespaces)
                guard !words.isEmpty else { return nil }
                let minutes = words.split(separator: " ").compactMap { Int($0) }.first
                if words.contains("recovery") { return PlannedSession(kind: .gym, workoutID: Workout.recoveryID) }
                if words.contains("tennis power") || words.contains("tennis mix: power") { return PlannedSession(kind: .gym, workoutID: "tennis-power") }
                if words.contains("tennis control") || words.contains("tennis mix: control") { return PlannedSession(kind: .gym, workoutID: "tennis-control") }
                if words.contains("rest") || words.contains("off") { return PlannedSession(kind: .rest) }
                if words.contains("volley") { return PlannedSession(kind: .volleyball, minutes: minutes ?? 90) }
                if words.contains("tennis") { return PlannedSession(kind: .tennis, minutes: minutes ?? 120) }
                if words.contains("stretch") || words.contains("mobility") || words.contains("yoga") {
                    let routine = StretchLibrary.find(words).first?.id ?? "full-body"
                    return PlannedSession(kind: .mobility, routineID: routine)
                }
                if words.contains("gym") || words.contains("lift") || words.contains("strength") || words.contains("leg")
                    || words.contains("upper") || words.contains("lower") || words.contains("full") || words.contains("prehab")
                    || words.contains("calisthenic") {
                    // The calisthenics days go by the muscles; without any it's the legs and core one.
                    let calisthenics = !words.contains("calisthenic") ? nil
                        : words.contains("shoulder") ? "calisthenic-shoulders"
                        : words.contains("chest") || words.contains("tricep") ? "calisthenic-chest"
                        : words.contains("back") || words.contains("bicep") ? "calisthenic-back" : "calisthenics"
                    let workout = calisthenics != nil ? calisthenics
                        : words.contains("upper") || words.contains("shoulder") ? "upper-shoulders"
                        : words.contains("lower") || words.contains("leg") ? "lower-power"
                        : words.contains("prehab") || words.contains("injury") ? "prehab"
                        : words.contains("full") ? "full-athletic" : nil
                    return PlannedSession(kind: .gym, workoutID: workout)
                }
                return nil
            }
    }
}

/// Today's training, adjusted to how recovered you are.
public struct TrainingDay: Equatable, Sendable {
    public enum Intensity: String, Sendable { case push = "Push", normal = "Train", easy = "Easy", rest = "Rest" }

    public var weekday: Int
    public var sessions: [PlannedSession]
    public var intensity: Intensity
    public var headline: String
    public var advice: String
    /// Stretch routines that go with today's sessions.
    public var warmUp: StretchRoutine?
    public var coolDown: StretchRoutine?

    /// Big picture: green recovery → push, yellow → train as planned, red → swap heavy lifting for
    /// injury-proofing and keep sport easy. Tennis or volleyball get their own warm-up and cool-down.
    public static func make(weekday: Int, plan: WeekPlan, recovery: Double?, yesterdayStrain: Double?) -> TrainingDay {
        var sessions = plan.sessions(on: weekday)
        let training = sessions.filter { $0.kind != .rest }

        var intensity: Intensity
        var headline: String
        var advice: String
        if plan.isEmpty {
            // No week plan: you just log what you do, so this only says how hard today can be.
            if let recovery, recovery < 34 {
                intensity = .easy
                headline = "Take it easy"
                advice = "Recovery is low (\(Int(recovery))%). Rest, stretch, or keep it light."
            } else if let recovery, recovery >= 67 {
                intensity = .push
                headline = "Ready to push"
                advice = "Recovery is high (\(Int(recovery))%). A good day to go hard."
            } else {
                intensity = .normal
                headline = "Steady day"
                advice = recovery.map { "Recovery is \(Int($0))%. Train normally, not to the limit." }
                    ?? "No recovery score yet, so go by feel."
            }
        } else if training.isEmpty {
            intensity = .rest
            headline = "Rest day"
            advice = "Rest makes you stronger: muscles rebuild today. A short mobility routine and a walk help you recover."
        } else if let recovery, recovery < 34 {
            intensity = .easy
            headline = "Take it easy"
            advice = "Recovery is low (\(Int(recovery))%). Heavy lifting is swapped for injury-proofing. Keep sport light and focus on technique."
            sessions = sessions.map { session in
                guard session.kind == .gym, session.workoutID != "prehab", session.workout?.isRecovery != true else { return session }
                return PlannedSession(id: session.id, kind: .gym, workoutID: "prehab")
            }
        } else if let recovery, recovery >= 67 {
            intensity = .push
            headline = "Ready to push"
            advice = "Recovery is high (\(Int(recovery))%). Go for it: add weight or a set on your main lifts, play at full intensity."
        } else {
            intensity = .normal
            headline = "Train as planned"
            if let recovery {
                advice = "Recovery is \(Int(recovery))%. Train normally, but leave 1–2 reps in the tank on heavy sets."
            } else {
                advice = "No recovery score yet, so go by feel. Leave 1–2 reps in the tank on heavy sets."
            }
        }
        if let yesterdayStrain, yesterdayStrain >= 16, intensity == .push {
            intensity = .normal
            headline = plan.isEmpty ? "Steady day" : "Train as planned"
            advice += " Yesterday was hard (strain \(Int(yesterdayStrain))), so warm up well."
        }

        let warmUp: StretchRoutine?
        let coolDown: StretchRoutine?
        if sessions.contains(where: { $0.kind == .volleyball }) {
            warmUp = StretchLibrary.routine("warmup-volleyball")
            coolDown = StretchLibrary.routine("post-volleyball")
        } else if sessions.contains(where: { $0.kind == .tennis }) {
            warmUp = StretchLibrary.routine("warmup-tennis")
            coolDown = StretchLibrary.routine("post-tennis")
        } else if let gym = sessions.first(where: { $0.kind == .gym })?.workout {
            warmUp = StretchLibrary.routine(gym.warmUpID)
            coolDown = StretchLibrary.routine(gym.coolDownID)
        } else if training.isEmpty, !plan.isEmpty {
            warmUp = nil
            coolDown = StretchLibrary.routine("rest-day")
        } else {
            warmUp = nil
            coolDown = nil
        }
        return TrainingDay(weekday: weekday, sessions: sessions, intensity: intensity, headline: headline, advice: advice,
                           warmUp: warmUp, coolDown: coolDown)
    }
}

/// Sessions and stretch routines you finished.
public struct TrainingLog: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public var id: String
        public var date: Date
        public var kind: SessionKind
        public var title: String
        public var minutes: Int
        public var isStretch: Bool
        /// Which stretches it had, for the Bend-O-Meter. Older entries don't have it.
        public var stretchIDs: [String]?

        public init(id: String = UUID().uuidString, date: Date, kind: SessionKind, title: String, minutes: Int, isStretch: Bool,
                    stretchIDs: [String]? = nil) {
            self.id = id
            self.date = date
            self.kind = kind
            self.title = title
            self.minutes = minutes
            self.isStretch = isStretch
            self.stretchIDs = stretchIDs
        }
    }

    public var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    public func entries(on day: DayKey, calendar: Calendar) -> [Entry] {
        // The day's two ends once, instead of a calendar sum for every entry: the week tables ask this for 56 days.
        let start = day.startDate(in: calendar), end = day.adding(days: 1, calendar: calendar).startDate(in: calendar)
        return entries.filter { $0.date >= start && $0.date < end }
    }

    /// Days in a row with at least one stretch routine, up to today (today may still be open).
    public func stretchStreak(today: DayKey, calendar: Calendar) -> Int {
        let days = Set(entries.filter(\.isStretch).map { DayKey($0.date, calendar: calendar) })
        var day = days.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var streak = 0
        while days.contains(day) {
            streak += 1
            day = day.adding(days: -1, calendar: calendar)
        }
        return streak
    }

    /// Bend-style consistency: % of the last `days` days with a stretch routine.
    public func stretchConsistency(today: DayKey, calendar: Calendar, days: Int = 14) -> Int {
        let stretched = Set(entries.filter(\.isStretch).map { DayKey($0.date, calendar: calendar) })
        let window = (0..<days).map { today.adding(days: -$0, calendar: calendar) }
        return Int((Double(window.filter(stretched.contains).count) / Double(days) * 100).rounded())
    }
}
