import Foundation

/// The moves that make a body hard to break: tendon holds, joint control, and the calisthenics steps
/// from easy to hard. Tendons like slow, heavy and steady work, so the holds are long and the lowering is slow.
extension TrainingLibrary {
    static let careMovements: [Movement] = [
        // Tendons and joints: holds without moving, then slow and heavy.
        m("wall-sit", "Wall sit hold", "figure.strengthtraining.traditional", .tendon, 4, "45 s", rest: 60, [.quads],
          how: "Back flat on a wall, slide down until you feel your thighs work without knee pain. Hold. Easy? One leg at a time.",
          why: "Loads the knee tendon with no bouncing. The first step when a knee complains."),
        m("calf-hold", "Calf raise hold", "figure.stand", .tendon, 4, "40 s", rest: 45, [.calves, .ankles],
          how: "Rise halfway up on both feet and hold still. Easy? One foot, or a dumbbell in your hand.",
          why: "A calm, strong load for the Achilles, the tendon every sprint and jump hangs on."),
        m("wrist-hold", "Neutral wrist hold", "hand.raised", .tendon, 4, "30 s each side", rest: 30, [.wrists],
          how: "Forearm on a table, hand over the edge with a light dumbbell. Wrist straight, thumb up. Hold it dead still.",
          why: "Teaches loose wrists to stay in the middle. Strength is what holds a hypermobile joint together, not stretching."),
        m("shoulder-hold", "Shoulder rotation hold", "figure.arms.open", .tendon, 4, "30 s each side", rest: 30, [.shoulders],
          how: "Elbow at your side, bent 90°. Push the back of your hand into a wall or band and hold. No movement.",
          why: "Works the rotator cuff tendons without rubbing a sore shoulder."),
        m("adductor-squeeze", "Groin squeeze", "figure.core.training", .tendon, 4, "20 s", rest: 30, [.hips],
          how: "On your back, knees bent, ball or pillow between them. Squeeze and hold, breathing on.",
          why: "Gentle load for the groin, before side lunges and Copenhagen planks."),
        m("forearm-rotation", "Slow forearm rotation", "arrow.triangle.2.circlepath", .tendon, 3, "10 each side", rest: 30, [.wrists],
          how: "Forearm on your thigh, hold a hammer or a dumbbell by one end. Turn palm up, then palm down, 3 seconds each way.",
          why: "Steady wrists and elbows for topspin, serves and off-centre hits."),
        m("tib-raise", "Shin raise", "figure.walk", .tendon, 3, "15", rest: 30, [.ankles],
          how: "Back against a wall, feet a step in front. Lift your toes as high as you can, lower slowly.",
          why: "Strong shins brake your landings, so less of the shock reaches the knee."),
        m("step-down", "Slow step-down", "figure.stairs", .prehab, 3, "8 each leg", rest: 45, [.quads, .hips],
          how: "Stand on a low step. Lower the other heel to the floor in 4 seconds, knee in line with your toes. Come back up.",
          why: "Knee control on one leg: the skill behind every stop, lunge and landing."),
        m("scap-push-up", "Shoulder-blade push-up", "figure.core.training", .prehab, 2, "12", rest: 30, [.shoulders, .upperBack],
          how: "Plank on your forearms, arms still. Let the chest sink between the shoulder blades, then push it away.",
          why: "Moves the shoulder blade well, so the shoulder joint doesn't have to."),
        m("farmer-carry", "Farmer's carry", "figure.walk", .strength, 3, "30 m", rest: 60, [.core, .wrists, .shoulders],
          how: "A heavy dumbbell in each hand. Walk tall with short steps, wrists straight.",
          why: "Grip, wrists, shoulders and core in one honest move."),
        // Calisthenics: pushing
        m("incline-push-up", "Incline push-up", "figure.core.training", .strength, 3, "10", rest: 60, [.chest, .shoulders],
          how: "Hands on a bench or bar, body in one line. Lower in 3 seconds, push away.",
          why: "A push-up you can do perfectly. Lower the bench as you get stronger."),
        m("push-up-handles", "Push-up on handles", "figure.core.training", .strength, 3, "10", rest: 60, [.chest, .shoulders, .core],
          how: "Hold two dumbbells or push-up handles so your wrists stay straight. Then a normal push-up.",
          why: "All of the push-up, none of the bent wrist."),
        m("decline-push-up", "Feet-up push-up", "figure.core.training", .strength, 3, "8", rest: 75, [.chest, .shoulders, .core],
          how: "Feet on a bench, hands on handles or the floor, ribs down. Slow down, fast up.",
          why: "More weight on the shoulders, the step after easy push-ups."),
        m("pike-push-up", "Pike push-up", "figure.core.training", .strength, 4, "6", rest: 90, [.shoulders, .upperBack],
          how: "Hips high, body in an upside-down V. Lower the top of your head in front of your hands, press back up. Easier: feet further away.",
          why: "Overhead strength with only your body, and the way in to a handstand push-up."),
        m("support-hold", "Dip support hold", "figure.strengthtraining.functional", .strength, 3, "20 s", rest: 60, [.shoulders, .chest],
          how: "On dip bars with straight arms, shoulders pushed down away from your ears. Hold still.",
          why: "Builds elbows and shoulders that are ready for dips."),
        m("dip", "Dip", "figure.strengthtraining.functional", .strength, 3, "6", rest: 90, [.chest, .shoulders],
          how: "Lower until your upper arms are level, lean slightly forward, press back up. No sinking deeper.",
          why: "One of the best body-weight presses there is."),
        m("diamond-push-up", "Close-hands push-up", "figure.core.training", .strength, 3, "8", rest: 75, [.chest, .shoulders, .core],
          how: "Hands close together under your chest, elbows next to your body. Lower slowly, push away.",
          why: "The push-up that works your triceps the most."),
        m("bench-dip", "Bench dip", "figure.strengthtraining.functional", .strength, 3, "10", rest: 60, [.shoulders, .chest],
          how: "Hands on a bench behind you, legs forward. Bend your elbows straight back, then push up. Not too deep.",
          why: "Triceps strength with only a bench."),
        // Calisthenics: pulling
        m("chin-up", "Chin-up", "figure.strengthtraining.traditional", .strength, 3, "6", rest: 120, [.upperBack, .shoulders],
          how: "Palms toward you, hang straight, pull your chin over the bar, lower in 3 seconds.",
          why: "Like a pull-up, with much more work for the biceps."),
        m("band-pull-up", "Band pull-up", "figure.strengthtraining.traditional", .strength, 4, "6", rest: 90, [.upperBack, .shoulders],
          how: "Loop a band over the bar and under a foot or knee. Chest to the bar, lower in 3 seconds.",
          why: "The full pull-up with a little help. Use a thinner band every few weeks."),
        m("weighted-pull-up", "Weighted pull-up", "figure.strengthtraining.traditional", .strength, 4, "5", rest: 150, [.upperBack, .shoulders],
          how: "Add a small plate or a dumbbell between your feet. Same clean pull-up.",
          why: "Keeps you getting stronger once body weight is easy."),
        // Calisthenics: legs
        m("reverse-lunge", "Reverse lunge", "figure.strengthtraining.functional", .strength, 3, "8 each leg", rest: 60, [.quads, .glutes],
          how: "Step back and sink straight down, front foot flat. Push up through the front heel.",
          why: "Single-leg strength that is friendlier to the knee than stepping forward."),
        m("box-pistol", "One-leg squat to a box", "figure.strengthtraining.functional", .strength, 3, "5 each leg", rest: 90, [.quads, .glutes, .ankles],
          how: "Stand on one leg in front of a bench, sit down slowly, stand up without a push. Lower the bench over time.",
          why: "Strength and balance together: the last step before a full pistol squat."),
        m("hip-thrust", "Hip thrust", "figure.strengthtraining.traditional", .strength, 3, "8", rest: 90, [.glutes, .hamstrings],
          how: "Upper back on a bench, weight on your hips. Drive up, squeeze for a second, ribs down.",
          why: "Heavy hip strength with hardly any load on the knees and back."),
        m("hamstring-walkout", "Hamstring walk-out", "figure.core.training", .prehab, 3, "6", rest: 60, [.hamstrings, .glutes],
          how: "In a bridge, walk your heels out in small steps, then back in. Hips stay up.",
          why: "The way in to the Nordic curl."),
        m("two-leg-calf-raise", "Slow calf raise", "figure.walk", .prehab, 3, "15", rest: 45, [.calves, .ankles],
          how: "Both feet on a step. Up in 2 seconds, down in 3, all the way.",
          why: "The start of strong calves and Achilles tendons."),
        // Lower abs, easy to hard: the pelvis curls up, the legs just come along.
        m("reverse-crunch", "Reverse crunch", "figure.core.training", .core, 3, "10", rest: 45, [.core],
          how: "On your back, knees over hips. Curl your tailbone off the floor, lower in 3 seconds. No swinging.",
          why: "Curls the pelvis up, which is the lower abs' job. If your hips stay on the floor, the hip flexors do the work."),
        m("knee-raise", "Hanging knee raise", "figure.core.training", .core, 3, "8", rest: 60, [.core],
          how: "Hang, lift the knees and then roll the pelvis up at the top. Pause. Lower slowly.",
          why: "The roll at the top is what you should feel low in your belly."),
        m("leg-raise", "Hanging leg raise", "figure.core.training", .core, 3, "6", rest: 75, [.core, .hips],
          how: "Hang, lift nearly straight legs past level and curl the pelvis up. No swing.",
          why: "Long legs are a long lever: a lot more work for the same move."),
        m("hollow-hold", "Hollow hold", "figure.core.training", .core, 3, "25 s", rest: 45, [.core],
          how: "On your back, lower back pressed down, shoulders and legs just off the floor. Too hard? Bend the knees.",
          why: "The basic shape of all calisthenics: a stiff, connected middle."),
        m("tuck-l-sit", "Tucked L-sit", "figure.core.training", .core, 3, "12 s", rest: 60, [.core, .shoulders],
          how: "Straight arms on dip bars or handles, lift your knees to your chest and hold.",
          why: "Core, shoulders and hip strength in one hold.")
    ]

    // MARK: Ladders

    /// The same job from easy to hard. You start low, and Umbra moves you up when a step feels easy.
    public static let ladders: [Ladder] = [
        Ladder(id: "push", title: "Push-ups", steps: ["incline-push-up", "push-up", "decline-push-up"]),
        Ladder(id: "pull", title: "Pull-ups", steps: ["band-pull-up", "pull-up", "weighted-pull-up"]),
        Ladder(id: "dip", title: "Dips", steps: ["support-hold", "dip"]),
        Ladder(id: "leg", title: "One-leg squats", steps: ["reverse-lunge", "split-squat", "box-pistol"]),
        Ladder(id: "hamstring", title: "Hamstrings", steps: ["hamstring-walkout", "nordic-curl"]),
        Ladder(id: "calf", title: "Calves", steps: ["two-leg-calf-raise", "calf-raise"]),
        Ladder(id: "lower-abs", title: "Lower abs", steps: ["reverse-crunch", "knee-raise", "leg-raise"]),
        Ladder(id: "hollow", title: "Core holds", steps: ["dead-bug", "hollow-hold", "tuck-l-sit"])
    ]

    public static func ladder(of movementID: String) -> Ladder? { ladders.first { $0.steps.contains(movementID) } }
}

public struct Ladder: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    /// Movement IDs, easiest first.
    public let steps: [String]
}
