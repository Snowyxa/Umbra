import Foundation

/// What you trained in the gym. You mark it after a session; Umbra counts the days since.
public enum GymFocus: String, Codable, CaseIterable, Identifiable, Sendable {
    case upper, lower, fullBody, chest, back, shoulders, arms, core

    public var id: String { rawValue }

    public var title: String { self == .fullBody ? "Full body" : rawValue.capitalized }

    /// The parts that got trained too: an upper body day is also a chest day.
    var includes: Set<GymFocus> {
        switch self {
        case .fullBody: return Set(Self.allCases)
        case .upper: return [.upper, .chest, .back, .shoulders, .arms]
        default: return [self]
        }
    }

    /// What a guided workout trains, so you don't have to mark it.
    public static func trained(by workoutID: String) -> [GymFocus]? {
        switch workoutID {
        case "lower-power": return [.lower]
        case "upper-shoulders": return [.upper]
        case "full-athletic": return [.fullBody]
        case "calisthenics": return [.fullBody, .core]
        default: return nil
        }
    }

    public struct LastTime: Equatable, Identifiable, Sendable {
        public let focus: GymFocus
        public let daysAgo: Int
        public var id: GymFocus { focus }

        public var text: String {
            switch daysAgo {
            case ...0: return "today"
            case 1: return "yesterday"
            default: return "\(daysAgo) days ago"
            }
        }
    }

    /// How long ago you trained everything you ever marked, the longest ago first.
    public static func lastTimes(_ activities: [ActivitySummary], today: DayKey, calendar: Calendar) -> [LastTime] {
        var latest: [GymFocus: DayKey] = [:]
        var marked: Set<GymFocus> = []
        for activity in activities {
            let day = activity.day(calendar: calendar)
            for focus in activity.focus ?? [] {
                marked.insert(focus)
                for part in focus.includes { latest[part] = max(latest[part] ?? day, day) }
            }
        }
        return allCases.filter(marked.contains).compactMap { focus in
            latest[focus].map { LastTime(focus: focus, daysAgo: max(0, calendar.dateComponents([.day], from: $0.startDate(in: calendar), to: today.startDate(in: calendar)).day ?? 0)) }
        }
        .enumerated()
        .sorted { $0.element.daysAgo == $1.element.daysAgo ? $0.offset < $1.offset : $0.element.daysAgo > $1.element.daysAgo }
        .map(\.element)
    }
}

extension Set {
    /// In when it was out, out when it was in.
    public mutating func toggle(_ member: Element) {
        if remove(member) == nil { insert(member) }
    }
}
