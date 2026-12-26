import Foundation

/// The picture that goes with an exercise: a drawing in two poses where there is a good one, or else a map
/// of the body with the muscles it works. `scripts/make_pictures.py` makes the files from this list.
public enum ExerciseArt {
    /// Exercise → the number of its drawing in Everkinetic. Only drawings that show the same move.
    static let drawings: [String: String] = [
        // Chest
        "bench-press": "0042", "incline-bench": "0043", "db-bench": "0055", "incline-db-bench": "0061", "cable-fly": "0048",
        "dip": "0054", "push-up": "0077", "decline-push-up": "0075", "pullover": "0046",
        // Back
        "deadlift": "0099", "barbell-row": "0026", "db-row": "0024", "cable-row": "0025", "t-bar-row": "0029",
        "lat-pulldown": "0095", "pull-up": "0087", "weighted-pull-up": "0087", "chin-up": "0090", "inverted-row": "0086",
        "back-extension": "0103",
        // Shoulders
        "overhead-press": "0004", "db-shoulder-press": "0038", "lateral-raise": "0018", "front-raise": "0033",
        "rear-delt-fly": "0032", "upright-row": "0014", "shrug": "0005",
        // Arms
        "biceps-curl": "0224", "barbell-curl": "0211", "hammer-curl": "0227", "preacher-curl": "0239", "cable-curl": "0212",
        "reverse-curl": "0257", "triceps-pushdown": "0205", "skull-crusher": "0183", "overhead-triceps": "0198",
        "close-grip-bench": "0049", "diamond-push-up": "0188", "bench-dip": "0162",
        // Legs
        "squat": "0122", "front-squat": "0138", "smith-squat": "0124", "hack-squat": "0123", "leg-press": "0127",
        "lunge": "0115", "reverse-lunge": "0129", "step-up": "0137", "leg-extension": "0142", "leg-curl": "0117",
        "romanian-deadlift": "0118", "hip-abduction": "0156", "hip-adduction": "0157", "standing-calf-raise": "0282",
        "seated-calf-raise": "0279",
        // Core
        "cable-crunch": "0288", "reverse-crunch": "0287", "ab-wheel": "0286", "side-plank": "0113"
    ]

    /// nil: no drawing, so show the muscle map.
    public static func drawing(_ id: String) -> String? { drawings[id] }

    /// Is there more to see than the small picture: a second pose, or a text on how to do it?
    public static func hasGuide(_ id: String) -> Bool { drawings[id] != nil || how(id) != nil }

    /// One or two short sentences on how to do it.
    public static func how(_ id: String) -> String? { TrainingLibrary.movement(id)?.how ?? lifts[id] }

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
