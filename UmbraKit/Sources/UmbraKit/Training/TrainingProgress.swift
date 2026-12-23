import Foundation

/// How a move felt, asked once when its sets are done.
public enum MoveFeeling: String, Codable, CaseIterable, Sendable {
    case easy, good, hard, pain

    public var title: String { rawValue.capitalized }
}

/// Where you are on every ladder, and what to change next time.
///
/// The rule is simple on purpose: two easy sessions in a row → one step up (or a bit more weight).
/// Two hard ones in a row → one step down. Pain → one step down straight away.
public struct TrainingProgress: Codable, Equatable, Sendable {
    /// Ladder ID → step (0 = easiest).
    public private(set) var steps: [String: Int] = [:]
    /// Movement ID → the last few feelings, oldest first.
    public private(set) var feelings: [String: [MoveFeeling]] = [:]

    public init() {}

    public enum Change: Equatable, Sendable {
        case same
        case up(String)
        case down(String)
        /// Top of its ladder, or not on one: do a little more of the same.
        case addLoad

        /// One line under the move.
        public var text: String? {
            switch self {
            case .same: return nil
            case .up(let name): return "Next time: \(name). You've earned it."
            case .down(let name): return "Next time: \(name), then build back up."
            case .addLoad: return "Next time: a little more weight, or 1–2 more reps."
            }
        }
    }

    /// The version of a move that fits you now.
    public func current(_ movementID: String) -> Movement? {
        guard let ladder = TrainingLibrary.ladder(of: movementID) else { return TrainingLibrary.movement(movementID) }
        return TrainingLibrary.movement(ladder.steps[step(of: ladder)])
    }

    public func step(of ladder: Ladder) -> Int { min(max(steps[ladder.id] ?? 0, 0), ladder.steps.count - 1) }

    public mutating func setStep(_ step: Int, of ladder: Ladder) {
        steps[ladder.id] = min(max(step, 0), ladder.steps.count - 1)
        for id in ladder.steps { feelings[id] = nil }
    }

    /// Saves how a move felt and says what changes.
    @discardableResult
    public mutating func record(_ feeling: MoveFeeling, for movementID: String) -> Change {
        let recent = Array(((feelings[movementID] ?? []) + [feeling]).suffix(4))
        feelings[movementID] = recent
        let twice = recent.count >= 2 && recent[recent.count - 2] == feeling
        let ladder = TrainingLibrary.ladder(of: movementID)
        switch feeling {
        case .good:
            return .same
        case .easy:
            guard twice else { return .same }
            feelings[movementID] = []
            guard let ladder, let here = ladder.steps.firstIndex(of: movementID), here + 1 < ladder.steps.count else { return .addLoad }
            setStep(here + 1, of: ladder)
            return .up(TrainingLibrary.movement(ladder.steps[here + 1])?.name ?? "the next step")
        case .hard, .pain:
            guard feeling == .pain || twice, let ladder, let here = ladder.steps.firstIndex(of: movementID), here > 0 else { return .same }
            setStep(here - 1, of: ladder)
            return .down(TrainingLibrary.movement(ladder.steps[here - 1])?.name ?? "the easier step")
        }
    }
}
