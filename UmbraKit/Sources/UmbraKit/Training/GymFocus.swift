import Foundation

/// What you trained in the gym. Umbra reads it from the sets you log, or you mark it after a session.
public enum GymFocus: String, Codable, CaseIterable, Identifiable, Sendable {
    case upper, lower, fullBody, chest, back, shoulders, arms, core

    public var id: String { rawValue }

    public var title: String { self == .fullBody ? "Full body" : rawValue.capitalized }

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
}

extension Set {
    /// In when it was out, out when it was in.
    public mutating func toggle(_ member: Element) {
        if remove(member) == nil { insert(member) }
    }
}
