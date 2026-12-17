import Foundation

/// A small, hand-written library of exercises the Coach can suggest: gentle rehab for common
/// aches, and simple sessions for training goals. The small on-device model is bad at making
/// exercises up, so it picks from here instead.
public struct Exercise: Equatable, Sendable {
    public var name: String
    public var dose: String
    public var how: String

    public init(_ name: String, _ dose: String, _ how: String) {
        self.name = name
        self.dose = dose
        self.how = how
    }
}

public struct ExercisePlan: Equatable, Sendable {
    public var title: String
    public var isRehab: Bool
    public var exercises: [Exercise]
    public var note: String

    /// One line per exercise, for the model and the chat card.
    public var text: String {
        var lines = ["\(title):"]
        lines += exercises.map { "- \($0.name), \($0.dose). \($0.how)" }
        lines.append(note)
        return lines.joined(separator: "\n")
    }
}

public enum ExerciseLibrary {
    /// When to stop and see a professional, added to every rehab plan.
    public static let redFlags = "Stop if the pain gets sharp or worse. See a doctor or physio for swelling, numbness, pain after a fall, or pain that doesn't ease after 1–2 weeks."

    /// Finds the best plan for a body part or goal ("knee", "my lower back hurts", "legs", "tennis").
    public static func plan(for topic: String) -> ExercisePlan? {
        let lower = topic.lowercased()
        let tokens = Set(lower.split { !$0.isLetter }.map(String.init))
        func has(_ words: [String]) -> Bool {
            words.contains { word in word.contains(" ") ? lower.contains(word) : tokens.contains(word) }
        }
        for entry in entries where has(entry.keys) {
            return entry.plan
        }
        return nil
    }

    /// The topics the Coach can ask for, shown in the tool description.
    public static let topics = "knee, lower back, neck, shoulder, elbow, wrist, ankle, hip, hamstring, calf, legs, upper body, core, mobility, tennis, recovery day"

    private struct Entry {
        let keys: [String]
        let plan: ExercisePlan
    }

    private static func rehab(_ title: String, _ exercises: [Exercise]) -> ExercisePlan {
        ExercisePlan(title: title, isRehab: true, exercises: exercises, note: redFlags)
    }

    private static func session(_ title: String, _ exercises: [Exercise], _ note: String) -> ExercisePlan {
        ExercisePlan(title: title, isRehab: false, exercises: exercises, note: note)
    }

    private static let entries: [Entry] = [
        Entry(keys: ["knee", "knees", "patella", "kneecap"], plan: rehab("Easy knee exercises", [
            Exercise("Straight-leg raise", "3 × 10 each leg", "Lying down, tense the thigh and lift the straight leg to the height of the other knee."),
            Exercise("Wall sit", "3 × 20–30 s", "Back on a wall, slide down only as far as it's pain-free."),
            Exercise("Step-ups", "3 × 8 each leg", "Low step, slow and controlled, knee in line with your toes."),
            Exercise("Glute bridge", "3 × 12", "Strong hips take load off the knee.")
        ])),
        Entry(keys: ["lower back", "back", "spine", "lumbar"], plan: rehab("Easy lower-back exercises", [
            Exercise("Cat–cow", "10 slow rounds", "On hands and knees, round then arch the back gently."),
            Exercise("Bird dog", "3 × 8 each side", "Reach the opposite arm and leg out, keep the back still."),
            Exercise("Glute bridge", "3 × 12", "Squeeze the glutes at the top, don't arch the lower back."),
            Exercise("Walk", "15–20 min", "Easy walking usually helps more than resting in bed.")
        ])),
        Entry(keys: ["neck", "stiff neck"], plan: rehab("Easy neck exercises", [
            Exercise("Chin tucks", "3 × 10", "Slide the chin straight back, hold 2 s."),
            Exercise("Side bend stretch", "2 × 20 s each side", "Ear to shoulder, gently, no pulling."),
            Exercise("Shoulder rolls", "15 slow rolls", "Backwards, big and relaxed.")
        ])),
        Entry(keys: ["shoulder", "shoulders", "rotator", "cuff"], plan: rehab("Easy shoulder exercises", [
            Exercise("Pendulum swings", "30 s each direction", "Lean on a table, let the arm hang and swing in small circles."),
            Exercise("Band external rotation", "3 × 12", "Elbow at your side, rotate the forearm outward slowly."),
            Exercise("Wall slides", "3 × 10", "Forearms on the wall, slide up only in the pain-free range."),
            Exercise("Scapula squeeze", "3 × 10", "Pull the shoulder blades back and down, hold 3 s.")
        ])),
        Entry(keys: ["elbow", "tennis elbow", "forearm", "golfer"], plan: rehab("Easy elbow exercises (tennis elbow)", [
            Exercise("Slow wrist lowering", "3 × 15", "Light weight, palm down: lower the wrist slowly over 3–4 s, use the other hand to lift."),
            Exercise("Isometric wrist hold", "5 × 30–45 s", "Push the back of the hand up against resistance without moving."),
            Exercise("Forearm stretch", "3 × 30 s", "Arm straight, palm down, gently bend the wrist with the other hand."),
            Exercise("Grip squeeze", "3 × 10", "Soft ball or towel, only if it doesn't hurt.")
        ])),
        Entry(keys: ["wrist", "wrists", "hand"], plan: rehab("Easy wrist exercises", [
            Exercise("Wrist circles", "10 each way", "Slow and relaxed."),
            Exercise("Prayer stretch", "3 × 20 s", "Palms together in front of the chest, lower the hands gently."),
            Exercise("Light wrist curls", "2 × 15", "Very light weight, both palm up and palm down.")
        ])),
        Entry(keys: ["ankle", "ankles", "sprain", "achilles"], plan: rehab("Easy ankle exercises", [
            Exercise("Ankle alphabet", "1–2 times", "Draw the alphabet in the air with your toes."),
            Exercise("Calf raises", "3 × 12", "Both feet, then one foot when it's easy."),
            Exercise("Single-leg balance", "3 × 30 s", "Near a wall. Harder: eyes closed.")
        ])),
        Entry(keys: ["hip", "hips", "groin", "glute"], plan: rehab("Easy hip exercises", [
            Exercise("Hip flexor stretch", "3 × 30 s each side", "Half-kneeling, tuck the pelvis and lean forward gently."),
            Exercise("Clamshells", "3 × 12 each side", "Lying on your side, knees bent, open the top knee."),
            Exercise("Glute bridge", "3 × 12", "Slow, squeeze at the top.")
        ])),
        Entry(keys: ["hamstring", "hamstrings"], plan: rehab("Easy hamstring exercises", [
            Exercise("Glute bridge", "3 × 12", "Then single-leg when it's easy."),
            Exercise("Gentle hamstring stretch", "3 × 30 s", "Heel on a low step, lean forward with a straight back."),
            Exercise("Walk", "10–20 min", "Gentle movement helps it heal.")
        ])),
        Entry(keys: ["calf", "calves", "shin", "shins"], plan: rehab("Easy calf exercises", [
            Exercise("Calf raises", "3 × 12", "Slow up, slower down."),
            Exercise("Wall calf stretch", "3 × 30 s each leg", "Straight back leg, heel down."),
            Exercise("Toe walks", "3 × 20 steps", "Short and light.")
        ])),
        Entry(keys: ["recovery", "rest", "rest day", "tired", "sore", "soreness", "doms"], plan: session("Recovery day (20–30 min)", [
            Exercise("Easy walk or bike", "20 min", "You should be able to talk easily."),
            Exercise("Foam rolling", "5–10 min", "Slow, on the sorest areas."),
            Exercise("Mobility routine", "10 min", "Gentle, no pain.")
        ], "Sleep is the best recovery: aim for your sleep goal tonight.")),
        Entry(keys: ["leg", "legs", "leg day", "lower body", "squat"], plan: session("Leg session (about 45 min)", [
            Exercise("Back squat or goblet squat", "4 × 6–8", "Hard but with 1–2 reps left."),
            Exercise("Romanian deadlift", "3 × 8", "Hips back, feel the hamstrings."),
            Exercise("Walking lunges", "3 × 10 each leg", "Long steps, upright chest."),
            Exercise("Calf raises", "3 × 12", "Full range."),
            Exercise("Plank", "3 × 40 s", "Finish with core.")
        ], "Rest 2 min between heavy sets. Skip it if your recovery is red.")),
        Entry(keys: ["upper body", "upper", "chest", "arms", "push", "pull"], plan: session("Upper-body session (about 45 min)", [
            Exercise("Bench press or push-ups", "4 × 6–10", "Controlled, full range."),
            Exercise("Pull-ups or lat pulldown", "4 × 6–10", "Chest up, pull the elbows down."),
            Exercise("Overhead press", "3 × 8", "Squeeze the glutes, no leaning back."),
            Exercise("Seated row", "3 × 10", "Pause with the shoulder blades back."),
            Exercise("Band external rotation", "2 × 15", "Good for tennis shoulders.")
        ], "Rest 90 s between sets.")),
        Entry(keys: ["core", "abs", "stomach"], plan: session("Core session (15 min)", [
            Exercise("Dead bug", "3 × 8 each side", "Lower back stays on the floor."),
            Exercise("Side plank", "3 × 30 s each side", "Straight line from head to feet."),
            Exercise("Pallof press", "3 × 10 each side", "Resist the twist."),
            Exercise("Plank", "3 × 40 s", "Squeeze glutes and abs.")
        ], "Fine to add after any session.")),
        Entry(keys: ["mobility", "stretch", "stretching", "flexible", "flexibility", "stiff"], plan: session("Mobility routine (15 min)", [
            Exercise("World's greatest stretch", "5 each side", "Lunge, elbow to the floor, rotate up."),
            Exercise("90/90 hip switches", "10 slow", "Sit tall, rotate the knees side to side."),
            Exercise("Thoracic rotations", "8 each side", "On hands and knees, hand behind the head."),
            Exercise("Downward dog to cobra", "8 slow", "Move with your breath.")
        ], "Great on rest days or after tennis.")),
        Entry(keys: ["tennis", "padel", "racket", "footwork", "agility"], plan: session("Tennis conditioning (30 min)", [
            Exercise("Lateral shuffles", "6 × 20 s", "Low stance, quick feet."),
            Exercise("Split-step jumps", "4 × 10", "Land soft and ready."),
            Exercise("Medicine-ball rotational throws", "3 × 8 each side", "Power from the hips."),
            Exercise("Single-leg Romanian deadlift", "3 × 8 each leg", "Balance and hamstrings."),
            Exercise("Band external rotation", "2 × 15", "Protects the serving shoulder.")
        ], "Do it on a day without a match."))

    ]
}
