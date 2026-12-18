import Foundation

/// The body parts a stretch or exercise works.
public enum BodyArea: String, CaseIterable, Sendable, Codable {
    case neck, shoulders, chest, upperBack, lowerBack, hips, glutes, hamstrings, quads, calves, ankles, wrists, core

    public var title: String {
        switch self {
        case .upperBack: return "Upper back"
        case .lowerBack: return "Lower back"
        default: return rawValue.capitalized
        }
    }
}

/// One stretch, Bend-style: how to do it, why, and what to watch out for.
public struct Stretch: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    /// SF Symbol shown big while you hold it.
    public let symbol: String
    /// Hold time (per side when `perSide`).
    public let seconds: Int
    public let perSide: Bool
    /// Moving (dynamic) instead of holding still: for warm-ups.
    public let isDynamic: Bool
    public let areas: [BodyArea]
    public let how: String
    public let benefit: String
    public let caution: String
}

/// One step of a routine as you play it: a stretch, and the side when it's done per side.
public struct RoutineStep: Equatable, Sendable {
    public enum Side: String, Sendable { case left = "Left side", right = "Right side" }
    public let stretch: Stretch
    public let side: Side?
    public let seconds: Int
}

public struct StretchRoutine: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let symbol: String
    public let stretchIDs: [String]

    /// Seconds to get into the next stretch.
    public static let transitionSeconds = 5

    public var stretches: [Stretch] { stretchIDs.compactMap(StretchLibrary.stretch) }

    /// Every hold in order: per-side stretches become a left and a right step.
    public var steps: [RoutineStep] {
        stretches.flatMap { stretch -> [RoutineStep] in
            stretch.perSide
                ? [RoutineStep(stretch: stretch, side: .left, seconds: stretch.seconds),
                   RoutineStep(stretch: stretch, side: .right, seconds: stretch.seconds)]
                : [RoutineStep(stretch: stretch, side: nil, seconds: stretch.seconds)]
        }
    }

    public var totalSeconds: Int {
        steps.reduce(0) { $0 + $1.seconds + Self.transitionSeconds }
    }

    /// "6 min"
    public var lengthText: String { "\(max(1, Int((Double(totalSeconds) / 60).rounded()))) min" }

    public var areas: [BodyArea] {
        var seen: [BodyArea] = []
        for area in stretches.flatMap(\.areas) where !seen.contains(area) { seen.append(area) }
        return seen
    }
}

public enum StretchLibrary {
    public static func stretch(_ id: String) -> Stretch? { all.first { $0.id == id } }
    public static func routine(_ id: String) -> StretchRoutine? { routines.first { $0.id == id } }

    private static func s(_ id: String, _ name: String, _ symbol: String, _ seconds: Int, perSide: Bool = false, dynamic: Bool = false,
                          _ areas: [BodyArea], how: String, benefit: String, caution: String) -> Stretch {
        Stretch(id: id, name: name, symbol: symbol, seconds: seconds, perSide: perSide, isDynamic: dynamic, areas: areas,
                how: how, benefit: benefit, caution: caution)
    }

    public static let all: [Stretch] = [
        // Neck and upper body
        s("neck-side", "Neck side bend", "figure.mind.and.body", 30, perSide: true, [.neck],
          how: "Sit tall. Tilt your ear towards your shoulder. Let the other shoulder drop.",
          benefit: "Eases a stiff neck from screens and sleep.", caution: "Gentle. No bouncing, no pulling on your head."),
        s("chin-tuck", "Chin tucks", "figure.stand", 30, [.neck, .upperBack],
          how: "Slide your chin straight back, hold 2 seconds, release. Keep going.",
          benefit: "Resets forward-head posture.", caution: "Look straight ahead, don't tip your head down."),
        s("doorway-chest", "Doorway chest stretch", "figure.arms.open", 30, perSide: true, [.chest, .shoulders],
          how: "Forearm on a doorframe, elbow at shoulder height. Step through until you feel the chest open.",
          benefit: "Opens a tight chest, so the shoulders sit back.", caution: "Stop if you feel pinching in the front of the shoulder."),
        s("cross-body", "Cross-body shoulder", "figure.cooldown", 30, perSide: true, [.shoulders, .upperBack],
          how: "Pull one straight arm across your chest with the other arm, just above the elbow.",
          benefit: "Back of the shoulder: it gets tight from serving and hitting.", caution: "Keep the shoulder down, away from your ear."),
        s("sleeper", "Sleeper stretch", "figure.rolling", 30, perSide: true, [.shoulders],
          how: "Lie on your side, upper arm on the floor at 90°. Gently press the forearm down towards the floor.",
          benefit: "Restores inner rotation, often lost in tennis and volleyball players.", caution: "Very gentle. Mild stretch only, never pain in the joint."),
        s("thread-needle", "Thread the needle", "figure.yoga", 30, perSide: true, [.upperBack, .shoulders],
          how: "On hands and knees, slide one arm under your body and rest that shoulder on the floor.",
          benefit: "Twists the upper back, for better rotation in your swing.", caution: "Keep your hips above your knees."),
        s("triceps-overhead", "Overhead triceps", "figure.flexibility", 30, perSide: true, [.shoulders],
          how: "Reach one hand down your back, push the elbow gently with the other hand.",
          benefit: "Back of the arm and the lats, for easier overhead reach.", caution: "Stand tall, don't arch your lower back."),
        s("wrist-flexor", "Wrist and forearm", "figure.strengthtraining.functional", 30, perSide: true, [.wrists],
          how: "Arm straight, palm up. Gently pull the fingers back with the other hand. Then palm down.",
          benefit: "Forearm muscles that grip the racket. Helps prevent tennis elbow.", caution: "Light pull, fingers relaxed."),
        s("child-pose", "Child's pose", "figure.mind.and.body", 45, [.lowerBack, .shoulders, .hips],
          how: "Kneel, sit back on your heels and walk your hands forward. Rest your forehead down.",
          benefit: "Calms you down and lengthens the whole back.", caution: "Put a pillow under your knees if they complain."),
        s("cat-cow", "Cat–cow", "figure.pilates", 40, dynamic: true, [.lowerBack, .upperBack],
          how: "On hands and knees, slowly round your back up, then let it sink and lift your chest. Breathe with it.",
          benefit: "Gets every part of the spine moving.", caution: "Slow and smooth, stay in a comfortable range."),
        s("open-book", "Open book", "figure.rolling", 30, perSide: true, [.upperBack, .chest],
          how: "Lie on your side, knees bent. Open the top arm like a book until it rests on the other side.",
          benefit: "Upper-back rotation for forehands and spikes.", caution: "Keep the knees together on the floor."),
        // Hips and back
        s("hip-flexor", "Kneeling hip flexor", "figure.strengthtraining.functional", 40, perSide: true, [.hips, .quads],
          how: "Half-kneel. Squeeze the glute of the back leg and shift your hips forward a little.",
          benefit: "Front of the hip. Tight from sitting, limits sprinting and jumping.", caution: "Don't arch your lower back: tuck your tailbone."),
        s("pigeon", "Pigeon", "figure.yoga", 45, perSide: true, [.glutes, .hips],
          how: "Front shin across the mat, back leg straight behind. Lower your chest over the front leg.",
          benefit: "Deep glute and hip opener.", caution: "Knee pain? Use the figure-4 stretch on your back instead."),
        s("figure-four", "Figure four", "figure.cooldown", 40, perSide: true, [.glutes, .hips, .lowerBack],
          how: "On your back, ankle over the other knee. Pull the bottom leg towards you.",
          benefit: "Glutes and the deep hip rotators, kind on the knees.", caution: "Keep your head on the floor."),
        s("frog", "Frog", "figure.pilates", 45, [.hips],
          how: "On hands and knees, knees wide and ankles in line with the knees. Rock back slowly.",
          benefit: "Inner thighs and groin: wide lunges and lateral moves.", caution: "Go slowly, use a soft surface."),
        s("butterfly", "Butterfly", "figure.mind.and.body", 40, [.hips],
          how: "Sit, soles of the feet together. Let the knees fall, lean forward with a long back.",
          benefit: "Groin and inner hips.", caution: "Don't push the knees down with your hands."),
        s("knee-to-chest", "Knees to chest", "figure.rolling", 40, [.lowerBack, .glutes],
          how: "On your back, hug both knees in. Rock gently side to side.",
          benefit: "Releases the lower back after a long day.", caution: "Breathe out as you pull in."),
        s("supine-twist", "Lying twist", "figure.rolling", 40, perSide: true, [.lowerBack, .glutes, .chest],
          how: "On your back, drop both bent knees to one side. Arms out wide, look the other way.",
          benefit: "Unwinds the lower back and opens the chest.", caution: "Shoulders stay on the floor."),
        s("worlds-greatest", "World's greatest stretch", "figure.cross.training", 30, perSide: true, dynamic: true, [.hips, .hamstrings, .upperBack],
          how: "Big lunge, hand inside the front foot. Rotate the other arm up to the sky, then straighten the front leg.",
          benefit: "Hips, hamstrings and upper back in one move. The best warm-up stretch.", caution: "Back knee off the floor, move with control."),
        // Legs
        s("hamstring-standing", "Standing hamstring", "figure.flexibility", 40, perSide: true, [.hamstrings],
          how: "Heel on a low step, leg straight. Hinge forward from the hips with a flat back.",
          benefit: "Back of the thigh, a common strain spot in sprints.", caution: "Hinge, don't round your back."),
        s("forward-fold", "Forward fold", "figure.flexibility", 40, [.hamstrings, .lowerBack, .calves],
          how: "Feet hip-width, soft knees. Let your upper body hang and your head relax.",
          benefit: "The whole back of the body in one stretch.", caution: "Roll up slowly when you're done."),
        s("quad-standing", "Standing quad", "figure.stand", 40, perSide: true, [.quads, .hips],
          how: "Hold your ankle behind you, knees together, push the hips forward slightly.",
          benefit: "Front of the thigh, worked hard by jumping and landing.", caution: "Hold a wall for balance."),
        s("calf-wall", "Calf against a wall", "figure.walk", 40, perSide: true, [.calves, .ankles],
          how: "Hands on a wall, one leg back, heel down. Lean in. Then bend the back knee a little.",
          benefit: "Calves and Achilles: they take every jump and push-off.", caution: "Keep the back heel on the floor."),
        s("adductor-side-lunge", "Side lunge stretch", "figure.strengthtraining.functional", 30, perSide: true, [.hips, .hamstrings],
          how: "Wide stance, sit into one hip, other leg straight with toes up.",
          benefit: "Inner thigh for split steps and lateral movement.", caution: "Knee in line with your toes."),
        s("ankle-rocks", "Ankle rocks", "figure.walk", 30, perSide: true, dynamic: true, [.ankles, .calves],
          how: "Half-kneel facing a wall. Rock the front knee towards the wall, heel down, and back.",
          benefit: "Ankle mobility for better landings and fewer sprains.", caution: "Heel stays down."),
        s("deep-squat", "Deep squat hold", "figure.strengthtraining.traditional", 40, [.hips, .ankles, .lowerBack],
          how: "Sit into a deep squat, heels down, elbows pushing the knees out. Hold something if needed.",
          benefit: "Hips, ankles and back together. Feels great after sitting.", caution: "Heels up? Put a small plate under them."),
        // Dynamic warm-up
        s("leg-swings-front", "Front leg swings", "figure.run", 30, perSide: true, dynamic: true, [.hamstrings, .hips],
          how: "Hold a wall, swing one leg forward and back, a little higher each time.",
          benefit: "Wakes up the hips for sprints and jumps.", caution: "Controlled, don't kick wildly."),
        s("leg-swings-side", "Side leg swings", "figure.run", 30, perSide: true, dynamic: true, [.hips],
          how: "Face a wall, swing one leg across your body and out to the side.",
          benefit: "Inner and outer hip for side-to-side movement.", caution: "Stand tall."),
        s("arm-circles", "Arm circles", "figure.arms.open", 30, dynamic: true, [.shoulders],
          how: "Small circles that grow bigger. Then the other direction.",
          benefit: "Warms up the shoulders before serving or spiking.", caution: "Smooth, no jerking."),
        s("band-pull-apart", "Pull-aparts", "figure.strengthtraining.functional", 30, dynamic: true, [.upperBack, .shoulders],
          how: "Arms straight in front with a band (or towel), pull it apart to your chest. Squeeze your shoulder blades.",
          benefit: "Switches on the upper back that protects the shoulder.", caution: "Don't shrug."),
        s("torso-rotations", "Torso rotations", "figure.taichi", 30, dynamic: true, [.upperBack, .core],
          how: "Feet wide, arms loose. Turn from side to side, let the arms swing, pivot the back foot.",
          benefit: "Rotation for groundstrokes and hitting.", caution: "Start slow, build speed."),
        s("walking-lunge-twist", "Lunge with a twist", "figure.cross.training", 40, dynamic: true, [.hips, .quads, .upperBack],
          how: "Step into a lunge, turn your chest over the front leg. Step through and repeat.",
          benefit: "Legs, hips and rotation in one warm-up move.", caution: "Knee stays above the ankle."),
        s("pogo-hops", "Pogo hops", "figure.jumprope", 20, dynamic: true, [.calves, .ankles],
          how: "Small quick hops on the balls of your feet, knees almost straight.",
          benefit: "Gets your ankles springy for quick feet.", caution: "Soft, quiet landings."),
        s("split-step", "Split steps", "figure.tennis", 30, dynamic: true, [.ankles, .quads],
          how: "Small hop, land wide on both feet, ready to push either way. Repeat with rhythm.",
          benefit: "Rehearses the first move of every point.", caution: "Land soft, knees bent."),
        s("approach-jumps", "Easy approach jumps", "figure.volleyball", 30, dynamic: true, [.quads, .calves, .hips],
          how: "Two-step approach, arms swing back, jump at about 60%. Land on both feet.",
          benefit: "Prepares knees and ankles for full jumps.", caution: "Build up: easy first, never max straight away."),
        // Calm down
        s("legs-up-wall", "Legs up the wall", "figure.mind.and.body", 60, [.hamstrings, .lowerBack],
          how: "Lie with your bottom near a wall, legs resting up it. Breathe slowly.",
          benefit: "Calms the nervous system before sleep and after hard days.", caution: "Bend the knees if the hamstrings pull."),
        s("box-breathing", "Slow breathing", "figure.mind.and.body", 60, [.core],
          how: "In for 4, hold 4, out for 6. Belly rises, shoulders stay still.",
          benefit: "Slower breathing lowers heart rate and helps you fall asleep.", caution: "Feel dizzy? Breathe normally.")
    ]

    public static let routines: [StretchRoutine] = [
        StretchRoutine(id: "wake-up", title: "Wake up", subtitle: "Loosen up after sleep", symbol: "sun.max",
                       stretchIDs: ["cat-cow", "child-pose", "worlds-greatest", "forward-fold", "neck-side", "doorway-chest"]),
        StretchRoutine(id: "post-tennis", title: "After tennis", subtitle: "Shoulder, forearm, hips and calves", symbol: "figure.tennis",
                       stretchIDs: ["cross-body", "sleeper", "wrist-flexor", "hip-flexor", "adductor-side-lunge", "calf-wall", "figure-four"]),
        StretchRoutine(id: "post-volleyball", title: "After volleyball", subtitle: "Knees, calves and shoulders", symbol: "figure.volleyball",
                       stretchIDs: ["quad-standing", "calf-wall", "hip-flexor", "hamstring-standing", "sleeper", "thread-needle", "child-pose"]),
        StretchRoutine(id: "post-lower", title: "After leg day", subtitle: "Hips, hamstrings and back", symbol: "figure.strengthtraining.traditional",
                       stretchIDs: ["hip-flexor", "pigeon", "hamstring-standing", "quad-standing", "supine-twist"]),
        StretchRoutine(id: "post-upper", title: "After upper body", subtitle: "Chest, shoulders and upper back", symbol: "figure.strengthtraining.functional",
                       stretchIDs: ["doorway-chest", "cross-body", "triceps-overhead", "thread-needle", "open-book", "child-pose"]),
        StretchRoutine(id: "hips", title: "Hips & lower back", subtitle: "For tight hips and a stiff back", symbol: "figure.yoga",
                       stretchIDs: ["cat-cow", "hip-flexor", "pigeon", "frog", "butterfly", "knee-to-chest", "supine-twist"]),
        StretchRoutine(id: "shoulders", title: "Overhead shoulders", subtitle: "Healthy shoulders for serves and spikes", symbol: "figure.arms.open",
                       stretchIDs: ["band-pull-apart", "doorway-chest", "sleeper", "cross-body", "thread-needle", "open-book"]),
        StretchRoutine(id: "full-body", title: "Full body", subtitle: "Head to toe", symbol: "figure.flexibility",
                       stretchIDs: ["neck-side", "doorway-chest", "cross-body", "cat-cow", "worlds-greatest", "hip-flexor", "pigeon",
                                    "hamstring-standing", "quad-standing", "calf-wall", "supine-twist"]),
        StretchRoutine(id: "rest-day", title: "Rest-day mobility", subtitle: "Move everything gently", symbol: "figure.cooldown",
                       stretchIDs: ["cat-cow", "deep-squat", "ankle-rocks", "open-book", "frog", "figure-four", "legs-up-wall"]),
        StretchRoutine(id: "wind-down", title: "Wind down", subtitle: "Slow stretches before sleep", symbol: "moon",
                       stretchIDs: ["child-pose", "supine-twist", "figure-four", "legs-up-wall", "box-breathing"]),
        StretchRoutine(id: "desk-reset", title: "Desk reset", subtitle: "After studying or sitting", symbol: "laptopcomputer",
                       stretchIDs: ["chin-tuck", "neck-side", "doorway-chest", "hip-flexor", "forward-fold"]),
        StretchRoutine(id: "warmup-tennis", title: "Tennis warm-up", subtitle: "Moving, before you play", symbol: "figure.tennis",
                       stretchIDs: ["pogo-hops", "leg-swings-front", "leg-swings-side", "walking-lunge-twist", "arm-circles",
                                    "band-pull-apart", "torso-rotations", "split-step"]),
        StretchRoutine(id: "warmup-volleyball", title: "Volleyball warm-up", subtitle: "Moving, before you play", symbol: "figure.volleyball",
                       stretchIDs: ["pogo-hops", "ankle-rocks", "leg-swings-front", "walking-lunge-twist", "arm-circles",
                                    "band-pull-apart", "approach-jumps"]),
        StretchRoutine(id: "warmup-gym", title: "Gym warm-up", subtitle: "Moving, before lifting", symbol: "dumbbell",
                       stretchIDs: ["cat-cow", "worlds-greatest", "leg-swings-front", "deep-squat", "band-pull-apart", "arm-circles"])
    ]

    /// Routines to browse (warm-ups are offered with the session they belong to).
    public static var browsable: [StretchRoutine] { routines.filter { !$0.id.hasPrefix("warmup") } }
    public static var warmUps: [StretchRoutine] { routines.filter { $0.id.hasPrefix("warmup") } }

    /// Routines that work a body part or match words ("tight hips", "shoulder", "sleep").
    public static func find(_ text: String) -> [StretchRoutine] {
        let lower = text.lowercased()
        let area = BodyArea.allCases.first { lower.contains($0.rawValue.lowercased()) || lower.contains($0.title.lowercased()) }
            ?? (lower.contains("shoulder") ? .shoulders : lower.contains("hip") ? .hips : lower.contains("back") ? .lowerBack
                : lower.contains("hamstring") ? .hamstrings : lower.contains("calf") ? .calves : lower.contains("neck") ? .neck : nil)
        let byWords = routines.filter { lower.contains($0.title.lowercased()) || lower.contains($0.id) }
        if !byWords.isEmpty { return byWords }
        if lower.contains("sleep") || lower.contains("bed") { return [routine("wind-down")!] }
        if lower.contains("tennis") { return [routine("post-tennis")!, routine("warmup-tennis")!] }
        if lower.contains("volley") { return [routine("post-volleyball")!, routine("warmup-volleyball")!] }
        guard let area else { return [] }
        return browsable.filter { $0.areas.contains(area) }
            .sorted { $0.stretches.filter { $0.areas.contains(area) }.count > $1.stretches.filter { $0.areas.contains(area) }.count }
    }
}

/// Where you are in a routine while it plays: a few seconds to get ready, then the hold, and so on.
/// Time only moves while playing, so pausing never eats the change-over time.
public struct RoutineClock: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case getReady(step: Int)
        case hold(step: Int)
        case finished
    }

    public let steps: [RoutineStep]
    public let transition: Int

    public init(routine: StretchRoutine, transition: Int = StretchRoutine.transitionSeconds) {
        steps = routine.steps
        self.transition = transition
    }

    public var totalSeconds: Double { Double(steps.reduce(0) { $0 + $1.seconds + transition }) }

    /// The phase, seconds left in it and how far through it (0...1), `elapsed` seconds in.
    public func state(at elapsed: Double) -> (phase: Phase, remaining: Double, progress: Double) {
        var time = max(0, elapsed)
        for (index, step) in steps.enumerated() {
            if time < Double(transition) {
                return (.getReady(step: index), Double(transition) - time, time / Double(max(1, transition)))
            }
            time -= Double(transition)
            if time < Double(step.seconds) {
                return (.hold(step: index), Double(step.seconds) - time, time / Double(step.seconds))
            }
            time -= Double(step.seconds)
        }
        return (.finished, 0, 1)
    }

    /// Elapsed time at the start of a step's get-ready phase (for skip and back).
    public func start(of step: Int) -> Double {
        Double(steps.prefix(max(0, min(step, steps.count))).reduce(0) { $0 + $1.seconds + transition })
    }
}
