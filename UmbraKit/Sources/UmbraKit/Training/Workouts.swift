import Foundation

/// One gym exercise, chosen for athletes: strong, fast and hard to injure, not just big.
public struct Movement: Identifiable, Equatable, Sendable {
    public enum Category: String, Sendable, CaseIterable {
        case power = "Power"
        case strength = "Strength"
        case prehab = "Injury-proofing"
        case core = "Core"
        case tendon = "Tendons and joints"
    }

    public let id: String
    public let name: String
    public let symbol: String
    public let category: Category
    public let sets: Int
    /// "5", "8 each leg", "30 s each side"
    public let reps: String
    public let restSeconds: Int
    public let areas: [BodyArea]
    public let how: String
    /// Why an athlete does this one.
    public let why: String

    /// "4 × 5"
    public var dose: String { "\(sets) × \(reps)" }
}

public struct Workout: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    /// For the small buttons on top of Workouts.
    public var shortTitle: String
    public let subtitle: String
    public let symbol: String
    public let minutes: Int
    public let movementIDs: [String]
    /// The moves to leave out first when time is short, in that order.
    public var extraIDs: [String] = []
    /// The move in its picture: the one you recognize the workout by.
    let coverID: String
    /// Stretch routines that go before and after.
    public let warmUpID: String
    public let coolDownID: String

    static let recoveryID = "recovery"
    /// Light on purpose: it isn't a gym session, so it never counts as one.
    public var isRecovery: Bool { id == Self.recoveryID }

    public var movements: [Movement] { movementIDs.compactMap(TrainingLibrary.movement) }

    public var cover: Movement? { TrainingLibrary.movement(coverID) }
}

/// The athletic gym program: power first, then strength, then injury-proofing.
///
/// Built around tennis and volleyball: jumping and landing (knees, ankles), rotation (core,
/// upper back) and overhead hitting (shoulders, elbows). Sources: NSCA/WTA tennis strength
/// guidelines, the FIVB injury-prevention notes (jumper's knee, ankle sprains) and shoulder
/// programs for overhead athletes.
public enum TrainingLibrary {
    public static func movement(_ id: String) -> Movement? { movements.first { $0.id == id } }
    public static func workout(_ id: String) -> Workout? { workouts.first { $0.id == id } }

    static func m(_ id: String, _ name: String, _ symbol: String, _ category: Movement.Category, _ sets: Int, _ reps: String,
                          rest: Int, _ areas: [BodyArea], how: String, why: String) -> Movement {
        Movement(id: id, name: name, symbol: symbol, category: category, sets: sets, reps: reps, restSeconds: rest,
                 areas: areas, how: how, why: why)
    }

    /// Everything, kept small on purpose: one good move per job, plus its easier and harder versions.
    public static let movements: [Movement] = base + careMovements

    private static let base: [Movement] = [
        // Power: always first, while you're fresh. Few reps, full speed.
        m("box-jump", "Box jump", "figure.step.training", .power, 4, "3", rest: 90, [.quads, .glutes, .calves],
          how: "Swing the arms, jump onto a box, land soft and quiet. Step down, don't jump down.",
          why: "Teaches explosive take-off and soft landings: higher jumps, safer knees."),
        m("lateral-bound", "Lateral bound", "figure.cross.training", .power, 3, "5 each side", rest: 60, [.glutes, .hips, .ankles],
          how: "Jump sideways off one leg, land on the other and hold for a second.",
          why: "Side-to-side power for wide balls and blocking footwork."),
        m("med-ball-rotation", "Med-ball rotational throw", "figure.taichi", .power, 4, "5 each side", rest: 60, [.core, .hips, .shoulders],
          how: "Side-on to a wall, load the back hip, throw the ball hard into the wall by turning the hips first.",
          why: "Hip-to-shoulder power: the engine of forehands, backhands and serves."),
        m("med-ball-slam", "Med-ball overhead slam", "figure.volleyball", .power, 3, "6", rest: 60, [.core, .shoulders],
          how: "Reach tall with the ball overhead, then slam it into the floor with your whole body.",
          why: "Overhead power for spikes and serves, without stress on the shoulder joint."),
        m("pogo-jumps", "Pogo jumps", "figure.jumprope", .power, 3, "20", rest: 45, [.calves, .ankles],
          how: "Quick bounces on the balls of your feet, short ground contact, knees nearly straight.",
          why: "Springy ankles and Achilles for quick first steps."),
        m("kb-swing", "Kettlebell swing", "figure.strengthtraining.functional", .power, 4, "10", rest: 60, [.glutes, .hamstrings, .core],
          how: "Hinge at the hips, snap them forward so the bell floats to chest height. Arms just guide it.",
          why: "Powerful hips for jumping and sprinting, and a strong back."),
        // Strength
        m("trap-bar-deadlift", "Trap-bar deadlift", "figure.strengthtraining.traditional", .strength, 4, "5", rest: 150, [.glutes, .hamstrings, .quads, .lowerBack],
          how: "Stand in the bar, hips back, chest up. Push the floor away and stand tall.",
          why: "The safest heavy lift for whole-body strength."),
        m("split-squat", "Rear-foot elevated split squat", "figure.strengthtraining.functional", .strength, 3, "6 each leg", rest: 90, [.quads, .glutes, .hips],
          how: "Back foot on a bench, sink straight down until the front thigh is level, drive back up.",
          why: "Single-leg strength, the way you actually move on court."),
        m("goblet-squat", "Goblet squat", "figure.strengthtraining.traditional", .strength, 3, "8", rest: 90, [.quads, .glutes],
          how: "Hold a dumbbell at your chest, sit down between your heels, elbows inside the knees.",
          why: "Deep, upright squat strength with a light load."),
        m("single-leg-rdl", "Single-leg Romanian deadlift", "figure.strengthtraining.functional", .strength, 3, "8 each leg", rest: 75, [.hamstrings, .glutes, .ankles],
          how: "Stand on one leg, hinge forward with a dumbbell, back leg straight behind you. Hips stay level.",
          why: "Hamstrings, balance and ankle stability in one move."),
        m("pull-up", "Pull-up", "figure.strengthtraining.traditional", .strength, 4, "6", rest: 120, [.upperBack, .shoulders],
          how: "Hang with straight arms, pull your chest to the bar, lower slowly. Use a band if needed.",
          why: "Strong lats and upper back balance all the pushing and hitting."),
        m("db-row", "One-arm dumbbell row", "figure.strengthtraining.functional", .strength, 3, "10 each side", rest: 75, [.upperBack],
          how: "Hand and knee on a bench, pull the dumbbell to your hip, squeeze the shoulder blade back.",
          why: "Upper-back strength that keeps the shoulder healthy."),
        m("landmine-press", "Half-kneeling landmine press", "figure.strengthtraining.functional", .strength, 3, "8 each side", rest: 75, [.shoulders, .core],
          how: "Kneel on one knee, press the end of the bar up and forward, ribs down.",
          why: "Overhead strength that's kind to the shoulder, plus anti-rotation core."),
        m("push-up", "Push-up", "figure.core.training", .strength, 3, "10", rest: 60, [.chest, .shoulders, .core],
          how: "Body in one straight line, lower your chest to a fist above the floor, push away.",
          why: "Pushing strength with free shoulder blades. Add a vest or go explosive when easy."),
        m("inverted-row", "Inverted row", "figure.strengthtraining.functional", .strength, 3, "10", rest: 60, [.upperBack],
          how: "Under a bar or rings, body straight, pull your chest up to it.",
          why: "Balances push-ups, great for posture."),
        // Injury-proofing
        m("nordic-curl", "Nordic hamstring curl", "figure.core.training", .prehab, 3, "5", rest: 90, [.hamstrings],
          how: "Kneel with your heels held down. Lower your body forward as slowly as you can, catch with your hands.",
          why: "Cuts hamstring strains by about half in studies on sprinting sports."),
        m("copenhagen", "Copenhagen plank", "figure.core.training", .prehab, 3, "20 s each side", rest: 45, [.hips, .core],
          how: "Side plank with the top leg on a bench, bottom leg free. Start with the knee on the bench.",
          why: "Strong groin muscles for lunges and lateral moves."),
        m("spanish-squat", "Spanish squat hold", "figure.strengthtraining.traditional", .prehab, 3, "45 s", rest: 60, [.quads],
          how: "Band behind your knees tied to something solid, sit back into a squat with upright shins.",
          why: "Loads the knee tendon gently: the go-to for jumper's knee."),
        m("calf-raise", "Slow single-leg calf raise", "figure.walk", .prehab, 3, "12 each leg", rest: 45, [.calves, .ankles],
          how: "On a step, rise up on one foot, lower slowly below the step over 3 seconds.",
          why: "Strong Achilles and calves for all the jumping and pushing off."),
        m("external-rotation", "External rotation at 90°", "figure.arms.open", .prehab, 3, "12 each side", rest: 45, [.shoulders],
          how: "Band at head height, elbow up at shoulder height and bent 90°. Rotate the hand up and back slowly.",
          why: "Rotator cuff strength that brakes the arm after serving and spiking."),
        m("ytw", "Y-T-W raises", "figure.arms.open", .prehab, 2, "8 each letter", rest: 45, [.upperBack, .shoulders],
          how: "Lying face down on an incline bench, light weights, lift the arms into a Y, then a T, then a W.",
          why: "Wakes up the small muscles that hold the shoulder blade in place."),
        m("wrist-eccentric", "Slow wrist extension", "figure.strengthtraining.functional", .prehab, 3, "15", rest: 30, [.wrists],
          how: "Forearm on your thigh, palm down, light dumbbell. Help it up with the other hand, lower slowly alone.",
          why: "The best-known exercise against tennis elbow."),
        m("single-leg-balance", "Single-leg balance reach", "figure.stand", .prehab, 2, "8 each leg", rest: 30, [.ankles, .hips],
          how: "Stand on one leg, reach the other foot forward, sideways and back without touching down.",
          why: "Ankle control that prevents sprains when you land on someone's foot."),
        // Core
        m("pallof-press", "Pallof press", "figure.core.training", .core, 3, "10 each side", rest: 45, [.core],
          how: "Side-on to a cable or band, press it straight out from your chest and don't let it turn you.",
          why: "A core that resists rotation, so power goes into the ball."),
        m("dead-bug", "Dead bug", "figure.core.training", .core, 3, "8 each side", rest: 30, [.core],
          how: "On your back, arms and knees up. Lower the opposite arm and leg slowly, lower back stays down.",
          why: "Deep core control that protects the lower back."),
        m("side-plank", "Side plank", "figure.core.training", .core, 3, "30 s each side", rest: 30, [.core, .hips],
          how: "On one forearm and the side of your foot, body straight, hips high.",
          why: "Side core and hip strength for cutting and landing.")
    ]

    /// Order inside a workout: power while you're fresh, then strength, then tendons and joints, then core.
    public static let workouts: [Workout] = [
        Workout(id: "lower-power", title: "Lower body + power", shortTitle: "Legs + power", subtitle: "Jumps, deadlift, single-leg strength", symbol: "figure.strengthtraining.traditional",
                minutes: 75, movementIDs: ["box-jump", "trap-bar-deadlift", "split-squat", "nordic-curl", "spanish-squat", "calf-raise", "copenhagen",
                                           "reverse-crunch", "single-leg-rdl", "tib-raise", "pogo-jumps"],
                extraIDs: ["pogo-jumps", "tib-raise", "single-leg-rdl", "copenhagen", "box-jump", "spanish-squat"], coverID: "split-squat",
                warmUpID: "warmup-gym", coolDownID: "post-lower"),
        Workout(id: "upper-shoulders", title: "Upper body + shoulders", shortTitle: "Upper body", subtitle: "Pull, press, throw, healthy shoulders", symbol: "figure.strengthtraining.functional",
                minutes: 75, movementIDs: ["med-ball-rotation", "pull-up", "landmine-press", "push-up", "db-row", "external-rotation", "forearm-rotation",
                                           "reverse-crunch", "pallof-press", "ytw", "farmer-carry"],
                extraIDs: ["ytw", "farmer-carry", "med-ball-rotation", "pallof-press", "db-row", "forearm-rotation"], coverID: "landmine-press",
                warmUpID: "warmup-gym", coolDownID: "post-upper"),
        Workout(id: "full-athletic", title: "Full-body athletic", shortTitle: "Full body", subtitle: "Power and strength in one session", symbol: "figure.cross.training",
                minutes: 60, movementIDs: ["kb-swing", "lateral-bound", "goblet-squat", "push-up", "inverted-row", "single-leg-rdl", "calf-raise", "hollow-hold", "side-plank"],
                extraIDs: ["lateral-bound", "side-plank", "calf-raise", "kb-swing"], coverID: "lateral-bound",
                warmUpID: "warmup-gym", coolDownID: "full-body"),
        Workout(id: "prehab", title: "Injury-proofing", shortTitle: "Injury-proof", subtitle: "Light: tendons, knees, ankles, shoulders, wrists", symbol: "cross.case",
                minutes: 30, movementIDs: ["wall-sit", "calf-hold", "wrist-hold", "external-rotation", "step-down", "single-leg-balance", "dead-bug", "scap-push-up"],
                extraIDs: ["scap-push-up", "dead-bug", "step-down"], coverID: "wall-sit",
                warmUpID: "warmup-gym", coolDownID: "rest-day"),
        // Four body-weight days that together train everything: shoulders, chest + triceps, back + biceps, legs + core.
        Workout(id: "calisthenic-shoulders", title: "Calisthenics: shoulders", shortTitle: "Cali shoulders", subtitle: "Front, side and rear delts", symbol: "figure.core.training",
                minutes: 50, movementIDs: ["pike-push-up", "decline-push-up", "inverted-row", "ytw", "scap-push-up", "tuck-l-sit"],
                extraIDs: ["tuck-l-sit", "scap-push-up"], coverID: "pike-push-up",
                warmUpID: "warmup-gym", coolDownID: "shoulders"),
        Workout(id: "calisthenic-chest", title: "Calisthenics: chest + triceps", shortTitle: "Cali chest", subtitle: "Push-ups and dips", symbol: "figure.core.training",
                minutes: 50, movementIDs: ["dip", "push-up", "diamond-push-up", "bench-dip", "scap-push-up", "hollow-hold"],
                extraIDs: ["hollow-hold", "scap-push-up", "bench-dip"], coverID: "dip",
                warmUpID: "warmup-gym", coolDownID: "post-upper"),
        Workout(id: "calisthenic-back", title: "Calisthenics: back + biceps", shortTitle: "Cali back", subtitle: "Pull-ups, chin-ups and rows", symbol: "figure.strengthtraining.traditional",
                minutes: 50, movementIDs: ["pull-up", "chin-up", "inverted-row", "ytw", "knee-raise"],
                extraIDs: ["knee-raise", "ytw"], coverID: "pull-up",
                warmUpID: "warmup-gym", coolDownID: "post-upper"),
        Workout(id: "calisthenics", title: "Calisthenics: legs + core", shortTitle: "Cali legs", subtitle: "One leg at a time, then the middle", symbol: "figure.core.training",
                minutes: 55, movementIDs: ["reverse-lunge", "nordic-curl", "calf-raise", "wall-sit", "reverse-crunch", "side-plank", "hollow-hold"],
                extraIDs: ["hollow-hold", "wall-sit", "side-plank"], coverID: "reverse-lunge",
                warmUpID: "warmup-gym", coolDownID: "post-lower"),
        // Jumps and throws need fresh legs, so this one is for a day away from a match.
        Workout(id: "tennis-power", title: "Tennis mix: power", shortTitle: "Tennis power", subtitle: "Throw, jump, pull and press. Not the day before a match", symbol: "figure.tennis",
                minutes: 60, movementIDs: ["med-ball-rotation", "lateral-bound", "pull-up", "dip", "split-squat", "external-rotation", "leg-raise"],
                extraIDs: ["external-rotation", "leg-raise", "lateral-bound"], coverID: "med-ball-rotation",
                warmUpID: "warmup-tennis", coolDownID: "post-tennis"),
        // Few sets for the legs and nothing that makes them sore.
        Workout(id: "tennis-control", title: "Tennis mix: control", shortTitle: "Tennis control", subtitle: "Balance, elbows, shoulders and core. Kind to your legs", symbol: "figure.tennis",
                minutes: 55, movementIDs: ["single-leg-balance", "push-up", "inverted-row", "step-down", "forearm-rotation", "external-rotation", "pallof-press", "side-plank"],
                extraIDs: ["side-plank", "step-down", "forearm-rotation"], coverID: "single-leg-balance",
                warmUpID: "warmup-tennis", coolDownID: "post-tennis"),
        Workout(id: Workout.recoveryID, title: "Recovery day", shortTitle: "Recovery", subtitle: "Easy and loose. You finish fresher than you started", symbol: "figure.cooldown",
                minutes: 35, movementIDs: ["dead-bug", "scap-push-up", "adductor-squeeze", "shoulder-hold", "wrist-hold"],
                extraIDs: ["wrist-hold", "adductor-squeeze"], coverID: "dead-bug",
                warmUpID: "rest-day", coolDownID: "hips")
    ]

    /// The tiles on the Workouts page. The other workouts are on top of "All exercises": they overlap with your own gym days.
    public static let featured: [Workout] = ["calisthenic-shoulders", "calisthenic-chest", "calisthenic-back", "calisthenics",
                                             "tennis-power", "tennis-control", "lower-power", Workout.recoveryID].compactMap(workout)
    public static let more: [Workout] = workouts.filter { !featured.contains($0) }

    /// Exercises for a goal, sport or body part ("jump higher", "tennis elbow", "shoulder", "core").
    public static func find(_ text: String) -> [Movement] {
        let lower = text.lowercased()
        func pick(_ ids: [String]) -> [Movement] { ids.compactMap(movement) }
        if lower.contains("elbow") || lower.contains("wrist") || lower.contains("forearm") {
            return pick(["wrist-eccentric", "wrist-hold", "forearm-rotation", "external-rotation"])
        }
        if lower.contains("knee") || lower.contains("patella") || lower.contains("jumper") {
            return pick(["spanish-squat", "wall-sit", "step-down", "split-squat", "calf-raise"])
        }
        if lower.contains("ankle") { return pick(["single-leg-balance", "calf-raise", "pogo-jumps"]) }
        if lower.contains("shoulder") { return pick(["external-rotation", "ytw", "landmine-press", "db-row"]) }
        if lower.contains("hamstring") { return pick(["nordic-curl", "single-leg-rdl", "kb-swing"]) }
        if lower.contains("groin") || lower.contains("adductor") { return pick(["copenhagen", "lateral-bound"]) }
        if lower.contains("back") { return pick(["dead-bug", "side-plank", "trap-bar-deadlift", "db-row"]) }
        if lower.contains("jump") || lower.contains("vertical") || lower.contains("volley") {
            return pick(["box-jump", "pogo-jumps", "trap-bar-deadlift", "split-squat", "spanish-squat", "calf-raise"])
        }
        if lower.contains("serve") || lower.contains("forehand") || lower.contains("rotation") || lower.contains("tennis") {
            return pick(["med-ball-rotation", "pallof-press", "landmine-press", "external-rotation", "lateral-bound"])
        }
        if lower.contains("speed") || lower.contains("quick") || lower.contains("agility") || lower.contains("footwork") {
            return pick(["lateral-bound", "pogo-jumps", "single-leg-rdl", "copenhagen"])
        }
        if lower.contains("lower ab") { return pick(["reverse-crunch", "knee-raise", "leg-raise", "hollow-hold"]) }
        if lower.contains("tendon") || lower.contains("isometric") { return pick(["wall-sit", "calf-hold", "wrist-hold", "shoulder-hold", "adductor-squeeze"]) }
        if lower.contains("balance") { return pick(["single-leg-balance", "single-leg-rdl", "step-down"]) }
        if lower.contains("calisthenic") { return pick(["push-up", "pull-up", "dip", "split-squat", "hollow-hold"]) }
        if lower.contains("core") || lower.contains("abs") { return pick(["pallof-press", "dead-bug", "side-plank", "med-ball-rotation"]) }
        if lower.contains("strong") || lower.contains("strength") {
            return pick(["trap-bar-deadlift", "split-squat", "pull-up", "landmine-press", "push-up"])
        }
        let category = Movement.Category.allCases.first { lower.contains($0.rawValue.lowercased()) }
        return category.map { cat in movements.filter { $0.category == cat } } ?? []
    }
}

extension TrainingLibrary {
    /// The workouts of these ids that this version knows.
    public static func pinned(_ ids: [String]) -> [Workout] { ids.compactMap(workout) }

    /// Puts a workout in the row, or takes it out again.
    public static func togglePin(_ id: String, in ids: inout [String]) {
        if ids.contains(id) { ids.removeAll { $0 == id } } else if workout(id) != nil { ids.append(id) }
    }

    /// What you can add to the row, the calisthenics and tennis ones first.
    public static let addable: [Workout] = featured + more
}
