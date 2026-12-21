import Foundation

/// The steps of "Try it on my wrist": count down, buzz, then ask whether you felt it.
public enum AlarmTest {
    /// Enough for the command to reach the band and be stored before it's due.
    public static let delay: TimeInterval = 10
    /// How long the buzzing screen shows before it asks.
    public static let buzz: TimeInterval = 6

    public enum Phase: Equatable, Sendable {
        case idle
        /// Seconds left, and how far the ring is (0…1).
        case countdown(seconds: Int, progress: Double)
        case buzzing
        case asking
    }

    public static func phase(fireAt: Date?, now: Date) -> Phase {
        guard let fireAt else { return .idle }
        let left = fireAt.timeIntervalSince(now)
        if left > 0 {
            return .countdown(seconds: Int(left.rounded(.up)), progress: Statistics.clamp(1 - left / delay, 0, 1))
        }
        return -left < buzz ? .buzzing : .asking
    }
}

extension AlarmProtocol.Strength {
    /// One line under the picker.
    public var detail: String {
        switch self {
        case .light: return "A soft buzz. For light sleepers."
        case .standard: return "A clear buzz with short pauses."
        case .strong: return "A hard buzz with short pauses."
        case .maximum: return "Long, hard buzzes with almost no pause."
        }
    }

    /// 1 (light) to 4 (maximum), for the bars in the picker.
    public var level: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}
