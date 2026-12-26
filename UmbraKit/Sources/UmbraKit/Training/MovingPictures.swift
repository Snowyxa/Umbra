import Foundation

/// Which exercises can be shown moving. Only where seeing it helps: basics like a pull-up keep a still picture,
/// just like moves a simple figure can't show well.
public enum MovingPictures {
    public static func has(_ id: String) -> Bool { ids.contains(id) }

    /// One or two short sentences to go with it.
    public static func how(_ id: String) -> String? {
        guard has(id) else { return nil }
        return lifts[id] ?? TrainingLibrary.movement(id)?.how
    }

    static let ids: Set<String> = Set(lifts.keys).union([
        // Core
        "pallof-press", "dead-bug", "reverse-crunch", "knee-raise", "leg-raise",
        // Whole body and legs
        "kb-swing", "med-ball-rotation", "med-ball-slam", "lateral-bound", "split-squat", "single-leg-rdl", "hip-thrust",
        "box-pistol", "step-down", "spanish-squat", "nordic-curl", "copenhagen", "hamstring-walkout", "tib-raise",
        // Shoulders and wrists
        "landmine-press", "external-rotation", "ytw", "scap-push-up", "wrist-eccentric", "forearm-rotation"
    ])

    /// Gym lifts that aren't in Umbra's own workouts, so they had no text yet.
    static let lifts: [String: String] = [
        "cable-crunch": "Kneel and hold the rope by your head. Curl your ribs toward your hips. Your hips stay still.",
        "hanging-leg-raise": "Hang still. Lift your legs and tip your hips up at the top. Lower slowly, don't swing.",
        "ab-wheel": "Start on your knees with a tight belly. Roll out only as far as your lower back stays flat.",
        "weighted-sit-up": "Hold the plate on your chest. Roll up one bit of your back at a time and lower slowly.",
        "wood-chop": "Pull the cable down across your body. Turn your hips and chest together, with long arms.",
        "russian-twist": "Lean back a little with a long back. Turn your chest from side to side, not only your arms.",
        "romanian-deadlift": "Push your hips back with soft knees and the bar close to your legs. Stop when your hamstrings are tight.",
        "back-extension": "Bend at the hips with a flat back. Come up until your body is one line, not further.",
        "pistol-squat": "Sit back on one leg with the other one in front. Keep your heel down.",
        "face-pull": "Pull the rope to your face with high elbows. End with your hands next to your ears.",
        "rear-delt-fly": "Open your arms wide with almost straight elbows. Move from the back of your shoulders.",
        "arnold-press": "Start with your palms facing you. Turn them forward while you press up.",
        "pullover": "Lower the weight behind your head with almost straight arms. Stop when you feel a stretch.",
        "skull-crusher": "Keep your upper arms still. Only your elbows bend, and the bar goes toward your forehead.",
        "overhead-triceps": "Point your elbows up and keep them there. Lower the weight behind your head, then stretch your arms."
    ]
}
