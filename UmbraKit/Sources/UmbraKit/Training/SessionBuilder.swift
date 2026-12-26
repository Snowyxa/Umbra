import Foundation

/// How you train: what makes the same app fit different bodies.
public struct TrainingProfile: Codable, Equatable, Sendable {
    public enum Focus: String, Codable, CaseIterable, Identifiable, Sendable {
        case lowerAbs, tendons, balance, calisthenics

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .lowerAbs: return "Lower abs"
            case .tendons: return "Tendons"
            case .balance: return "Balance"
            case .calisthenics: return "Calisthenics"
            }
        }
    }

    /// Time for one gym session, warm-up included.
    public var sessionMinutes = 75
    public static let minuteChoices = [30, 45, 60, 75, 90, 120]
    public var focus: Set<Focus> = [.tendons]
    /// Joints that bend further than normal. They get strength, not more stretching.
    public var hypermobile: Set<BodyArea> = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TrainingProfile()
        sessionMinutes = (try? box.decode(Int.self, forKey: .sessionMinutes)) ?? defaults.sessionMinutes
        // Read as plain names, so a choice from a newer version never wipes the rest.
        focus = (try? box.decode([String].self, forKey: .focus)).map { Set($0.compactMap(Focus.init(rawValue:))) } ?? defaults.focus
        hypermobile = (try? box.decode([String].self, forKey: .hypermobile)).map { Set($0.compactMap(BodyArea.init(rawValue:))) } ?? []
    }
}

/// Everything about your body and training that Umbra adapts to. Saved as one piece.
public struct TrainingCare: Codable, Equatable, Sendable {
    public var profile = TrainingProfile()
    public var injuries: [Injury] = []
    public var progress = TrainingProgress()
    public var shoes = ShoeGuide.Answers()

    public init() {}

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        profile = (try? box.decode(TrainingProfile.self, forKey: .profile)) ?? .init()
        injuries = (try? box.decode([Injury].self, forKey: .injuries)) ?? []
        progress = (try? box.decode(TrainingProgress.self, forKey: .progress)) ?? .init()
        shoes = (try? box.decode(ShoeGuide.Answers.self, forKey: .shoes)) ?? .init()
    }

    /// What training listens to. With the Injuries page off, the log is kept but nothing is changed because of it.
    public func following(injuries isOn: Bool) -> TrainingCare {
        guard !isOn else { return self }
        var copy = self
        copy.injuries = []
        return copy
    }

    public var activeInjuries: [Injury] { injuries.filter(\.isActive).sorted { $0.pain > $1.pain } }
}

/// One line of today's session: the move, and why it's there if it isn't the usual one.
public struct SessionMove: Equatable, Identifiable, Sendable {
    public var movement: Movement
    public var note: String?
    public var id: String { movement.id }
}

/// Turns a standard workout into yours: your step on each ladder → around your injuries → plus rebuilding → inside your time.
public enum SessionBuilder {
    static let warmUpMinutes = 8

    public static func build(_ workout: Workout, care: TrainingCare) -> [SessionMove] {
        let injuries = care.activeInjuries
        let blocked = MoveSafety.blocked(by: injuries)
        let looseWrists = care.profile.hypermobile.contains(.wrists)
        var moves: [SessionMove] = []
        var droppable: [String] = []
        func add(_ id: String, note: String?) {
            // Never the same job twice: not the same move, and not another step of the same ladder.
            let ladder = TrainingLibrary.ladder(of: id)?.id
            guard !moves.contains(where: { $0.id == id || (ladder != nil && TrainingLibrary.ladder(of: $0.id)?.id == ladder) }),
                  let movement = TrainingLibrary.movement(id) else { return }
            moves.append(SessionMove(movement: movement, note: note))
        }

        // 1. Rebuilding comes first, while you're fresh. At most two injuries, two moves each.
        for injury in injuries.prefix(2) where injury.pain < 8 {
            for id in injury.area.rebuild[injury.stage] where MoveSafety.isSafe(id, blocked: blocked) {
                add(id, note: "For your \(injury.title.lowercased())")
            }
        }
        var fixed = Set(moves.map(\.id))

        // 2. The workout itself, each move at your step and around what hurts.
        for id in workout.movementIDs {
            guard let mine = care.progress.current(id) else { continue }
            var chosen = mine.id
            var note: String?
            if !MoveSafety.isSafe(mine.id, blocked: blocked) {
                guard let other = MoveSafety.replacement(for: mine.id, blocked: blocked) else { continue }
                note = "Instead of \(mine.name.lowercased())"
                chosen = other
            } else if looseWrists, MoveSafety.stresses[mine.id]?.contains(.bentWrist) == true {
                chosen = "push-up-handles"
                note = "Straight wrists, because yours are very mobile"
            }
            add(chosen, note: note)
            if workout.extraIDs.contains(id), !fixed.contains(chosen) { droppable.append(chosen) }
        }

        // 3. What you want more of.
        // A recovery day stays short and light.
        let focus = workout.isRecovery ? [] : care.profile.focus
        if focus.contains(.lowerAbs), !moves.contains(where: { TrainingLibrary.ladder(of: $0.id)?.id == "lower-abs" }),
           let abs = care.progress.current("reverse-crunch"), MoveSafety.isSafe(abs.id, blocked: blocked) { add(abs.id, note: nil) }
        if focus.contains(.tendons), !moves.contains(where: { $0.movement.category == .tendon }) {
            add(["upper-shoulders", "calisthenic-shoulders", "calisthenic-chest"].contains(workout.id) ? "shoulder-hold" : "calf-hold", note: nil)
        }
        if focus.contains(.balance), !moves.contains(where: { $0.id == "single-leg-balance" }) {
            add("single-leg-balance", note: nil)
        }

        // What you asked for stays in, also on a short day.
        if focus.contains(.lowerAbs) { fixed.formUnion(moves.map(\.id).filter { TrainingLibrary.ladder(of: $0)?.id == "lower-abs" }) }
        if focus.contains(.balance) { fixed.insert("single-leg-balance") }

        // 4. Too long? Leave out the extras, least important first. Never the rebuilding or your focus.
        let order = workout.extraIDs.compactMap { care.progress.current($0)?.id }
        droppable.sort { (order.firstIndex(of: $0) ?? -1) < (order.firstIndex(of: $1) ?? -1) }
        for id in droppable where !fixed.contains(id) && minutes(moves) > care.profile.sessionMinutes { moves.removeAll { $0.id == id } }
        // Still too long (a 30-minute day): keep the first ones, they matter most.
        while minutes(moves) > care.profile.sessionMinutes, moves.count > 3, let last = moves.last(where: { !fixed.contains($0.id) }) {
            moves.removeAll { $0.id == last.id }
        }
        return moves
    }

    /// Warm-up, then every set with its rest. About 40 seconds a set, double when it's per side.
    public static func minutes(_ moves: [SessionMove]) -> Int {
        let seconds = moves.reduce(0) { total, move in
            let work = move.movement.reps.contains("each") ? 70 : 40
            return total + move.movement.sets * (work + move.movement.restSeconds) + 45
        }
        return warmUpMinutes + Int((Double(seconds) / 60).rounded())
    }
}
