import Foundation

/// What to look for in a shoe. A small extra that stands on its own: delete this file, `ShoeGuideView`
/// and the `shoes` line in `TrainingCare`, and it's gone.
///
/// Honest about the proof: a Cochrane review (2022, 11,240 people) found that picking running shoes by foot
/// shape probably makes little or no difference to injuries. So the sport and comfort lead, foot shape comes second.
public enum ShoeGuide {
    public enum Arch: String, Codable, CaseIterable, Sendable { case flat = "Flat", normal = "Normal", high = "High" }
    public enum Use: String, Codable, CaseIterable, Sendable {
        case tennis = "Tennis", gym = "Gym", running = "Running", volleyball = "Volleyball", everyday = "Every day"
    }

    public struct Answers: Codable, Equatable, Sendable {
        public var arch: Arch?
        public var use: Use = .tennis
        /// Feet, shins or knees hurt after a day on them.
        public var sore = false
        public init() {}
    }

    /// The wet-foot test, the way to answer `Arch`.
    public static let test = "Wet your foot and step on cardboard. The whole sole shows: flat. A clear curve inside: normal. Only heel and ball: high."

    public static func lookFor(_ answers: Answers) -> [String] {
        var list: [String]
        switch answers.use {
        case .tennis: list = ["A real tennis shoe: running shoes tip over when you move sideways", "The sole for your court: clay (herringbone) or hard court", "Stiff sides, and a heel that doesn't slip"]
        case .gym: list = ["A flat, firm sole, so you stand steady when you lift", "Wide enough for your toes to spread"]
        case .running: list = ["The pair that feels best straight away in the shop", "A thumb's width of space in front of your toes"]
        case .volleyball: list = ["An indoor shoe with a grippy gum sole", "Soft under the ball of the foot, for landings"]
        case .everyday: list = ["Room for your toes, and a heel that holds", "Change pairs through the week"]
        }
        switch answers.arch {
        case .flat?: list.append(answers.use == .gym ? "Barely any arch support needed here: lifting strengthens your feet" : "Firm in the middle: it shouldn't twist like a towel. Try one with some arch support next to one without")
        case .high?: list.append("A bit more cushioning, because a high arch gives less")
        case .normal?, nil: break
        }
        if answers.sore { list.append("Try a ready-made insole before an expensive one. Still sore after a few weeks? See a podiatrist (podoloog)") }
        return list
    }

    public static let proof = "Flat feet are often fine as they are. In studies, choosing running shoes by foot shape probably didn't prevent injuries. The right shoe for the sport and comfort come first. Calf raises and balance work make the foot itself stronger."
}
