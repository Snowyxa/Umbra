import Foundation

/// One step of a gym day: a single exercise, or a few you do in turns before you rest.
public struct GymStep: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var lifts: [String]
    public var id: String { lifts.joined(separator: "+") }
    public var isCombined: Bool { lifts.count > 1 }

    public init(_ lifts: String...) { self.lifts = lifts }

    /// "Pull-up + Muscle-up"
    public var title: String { lifts.compactMap { LiftLibrary.lift($0)?.name }.joined(separator: " + ") }
}

/// The exercises of one gym day, in your order. An exercise is in it once.
public struct GymPlan: Codable, Equatable, Sendable {
    public private(set) var steps: [GymStep]

    /// More than this at once doesn't fit on the screen.
    public static let mostCombined = 3

    public init(lifts: [String] = []) {
        var seen: Set<String> = []
        steps = lifts.filter { LiftLibrary.lift($0) != nil && seen.insert($0).inserted }.map { GymStep($0) }
    }

    public var lifts: [String] { steps.flatMap(\.lifts) }

    /// The step an exercise is in.
    public func index(of lift: String) -> Int? { steps.firstIndex { $0.lifts.contains(lift) } }

    /// At the end. Nothing happens when it's already in there.
    public mutating func add(_ lift: String) {
        guard LiftLibrary.lift(lift) != nil, index(of: lift) == nil else { return }
        steps.append(GymStep(lift))
    }

    public mutating func remove(_ lift: String) {
        for index in steps.indices { steps[index].lifts.removeAll { $0 == lift } }
        steps.removeAll(where: \.lifts.isEmpty)
    }

    /// Another exercise in the same place. Was the new one somewhere else in the plan? Then it moves here.
    public mutating func swap(_ old: String, for new: String) {
        guard old != new, LiftLibrary.lift(new) != nil, index(of: old) != nil else { return }
        remove(new)
        guard let index = index(of: old), let place = steps[index].lifts.firstIndex(of: old) else { return }
        steps[index].lifts[place] = new
    }

    public func canCombine(_ lift: String) -> Bool { index(of: lift).map { steps[$0].lifts.count < Self.mostCombined } ?? false }

    /// Puts another exercise in the step of this one: a set of each, then rest.
    public mutating func combine(_ lift: String, with other: String) {
        guard lift != other, LiftLibrary.lift(other) != nil, canCombine(lift), index(of: lift) != index(of: other) || index(of: other) == nil else { return }
        remove(other)
        if let index = index(of: lift) { steps[index].lifts.append(other) }
    }

    /// Makes separate steps of a combined one again.
    public mutating func split(_ step: GymStep) {
        guard let index = steps.firstIndex(of: step) else { return }
        steps.replaceSubrange(index...index, with: step.lifts.map { GymStep($0) })
    }

    /// The same numbers as a list on screen gives: `target` counts the rows before anything moved.
    public mutating func move(from: IndexSet, to target: Int) {
        let picked = from.filter(steps.indices.contains)
        let moved = picked.map { steps[$0] }
        var rest = steps
        for index in picked.reversed() { rest.remove(at: index) }
        let place = target - picked.filter { $0 < target }.count
        rest.insert(contentsOf: moved, at: min(max(0, place), rest.count))
        steps = rest
    }

    /// Where you were: the step of the exercise you started last that day. The first one when you haven't started.
    public func current(in log: StrengthLog, on day: DayKey) -> Int {
        log.lifts(on: day).reversed().lazy.compactMap { index(of: $0.liftID) }.first ?? 0
    }

    /// In a combined step you only rest after the last exercise.
    public func restsAfter(_ lift: String) -> Bool { index(of: lift).map { steps[$0].lifts.last == lift } ?? true }
}

/// The gym days you changed yourself. A day you never touched keeps following your last sessions.
public struct GymPlans: Codable, Equatable, Sendable {
    private struct Other: Codable, Equatable {
        var day: DayKey
        var plan: GymPlan
    }

    /// By the raw name of the gym day, so a name from a newer version can't break the file.
    private var days: [String: GymPlan] = [:]
    /// Something else than your usual days: only for the day itself.
    private var other: Other?

    public init() {}

    public func isYours(_ focus: GymFocus?) -> Bool { focus.map { days[$0.rawValue] != nil } ?? false }

    /// Your own list, or else the exercises Umbra expects.
    public func plan(for focus: GymFocus?, on day: DayKey, usual: [String]) -> GymPlan {
        guard let focus else { return other?.day == day ? other?.plan ?? GymPlan() : GymPlan(lifts: usual) }
        return days[focus.rawValue] ?? GymPlan(lifts: usual)
    }

    public mutating func save(_ plan: GymPlan, for focus: GymFocus?, on day: DayKey) {
        if let focus { days[focus.rawValue] = plan } else { other = Other(day: day, plan: plan) }
    }

    /// Back to what Umbra suggests.
    public mutating func reset(_ focus: GymFocus) { days[focus.rawValue] = nil }
}
