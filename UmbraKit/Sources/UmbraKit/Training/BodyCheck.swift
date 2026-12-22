import Foundation

/// A guided check for a sore spot, in the order a physio works: danger signs first, then where, then small tests.
/// It gives the pattern your answers fit best. It can't see or feel you, so it's a direction, not a diagnosis.
public struct BodyCheck: Identifiable, Equatable, Sendable {
    public struct Option: Equatable, Sendable {
        public let text: String
        /// Cause ID → how much this answer points at it.
        public let points: [String: Int]
    }

    public struct Test: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        public let how: String
        public let options: [Option]
    }

    public struct Cause: Identifiable, Equatable, Sendable {
        public let id: String
        public let title: String
        /// What it is, in plain words.
        public let plain: String
        /// What to do first.
        public let first: String
        /// Better examined by a person than trained away.
        public var needsPhysio = false
    }

    public let area: InjuryArea
    /// Any yes ends the check: this needs a doctor.
    public let dangerSigns: [String]
    public let tests: [Test]
    public let causes: [Cause]
    public var id: String { area.rawValue }

    public struct Result: Equatable, Sendable {
        public var cause: Cause
        public var second: Cause?
        /// True when one pattern clearly stands out.
        public var isClear: Bool
    }

    /// `answers`: test ID → chosen option. Every cause is scored against the most it could have got,
    /// so a cause with more tests has no head start.
    public func result(_ answers: [String: Int]) -> Result? {
        var got: [String: Int] = [:], possible: [String: Int] = [:]
        for test in tests {
            guard let chosen = answers[test.id], test.options.indices.contains(chosen) else { continue }
            for cause in causes {
                got[cause.id, default: 0] += test.options[chosen].points[cause.id] ?? 0
                possible[cause.id, default: 0] += test.options.map { $0.points[cause.id] ?? 0 }.max() ?? 0
            }
        }
        func share(_ cause: Cause) -> Double {
            let most = possible[cause.id] ?? 0
            return most > 0 ? Double(got[cause.id] ?? 0) / Double(most) : 0
        }
        // Equal scores: the one that needs a person goes first, to be safe.
        let ranked = causes.sorted { share($0) != share($1) ? share($0) > share($1) : $0.needsPhysio && !$1.needsPhysio }
        guard let top = ranked.first, share(top) > 0 else { return nil }
        let runnerUp = ranked.dropFirst().first.flatMap { share($0) >= 0.4 ? $0 : nil }
        let lead = share(top) - (ranked.dropFirst().first.map(share) ?? 0)
        return Result(cause: top, second: runnerUp, isClear: share(top) >= 0.6 && lead >= 0.2)
    }

    // MARK: The checks

    public static func check(_ area: InjuryArea) -> BodyCheck? { all.first { $0.area == area } }

    private static func t(_ id: String, _ title: String, _ how: String, _ options: [(String, [String: Int])]) -> Test {
        Test(id: id, title: title, how: how, options: options.map { Option(text: $0.0, points: $0.1) })
    }

    private static let general = ["Numb, tingling or suddenly weak", "Fever, or the spot is hot and red", "Pain that wakes you every night, whatever you do"]

    public static let all: [BodyCheck] = [knee, wrist, shoulder, elbow, ankle, lowerBack]

    static let knee = BodyCheck(
        area: .knee,
        dangerSigns: ["It swelled up fast after a twist or a fall", "It locks, or gives way under you", "You can't take four steps on it, or can't bend it to 90°"] + general,
        tests: [
            t("where", "Point with one finger", "Where is the worst spot?", [
                ("Just under the kneecap", ["tendon": 3]), ("Around or behind the kneecap", ["kneecap": 3]),
                ("The inner or outer joint line", ["joint": 3]), ("The outside, just above the joint", ["band": 3])]),
            t("squat", "Slow one-leg squat", "Hold a wall. Stand on the sore leg, heels on a small plate or book, and bend slowly to about 60°. Stop if it's sharp.", [
                ("Pain in one small spot under the kneecap", ["tendon": 3]), ("A wide ache at the front", ["kneecap": 2]),
                ("Deep inside, or it catches", ["joint": 3]), ("No pain", ["band": 1])]),
            t("warm", "During sport", "How does it behave when you play?", [
                ("Better once I'm warm, worse the next morning", ["tendon": 3]), ("Worse on stairs down, or after sitting long", ["kneecap": 3]),
                ("Starts after a set distance of running", ["band": 3]), ("Hurts when I twist or turn", ["joint": 3])]),
            t("jump", "Ten small hops", "On the sore leg, only if walking is pain-free.", [
                ("More pain with every hop, same small spot", ["tendon": 3]), ("A dull ache at the front", ["kneecap": 1]),
                ("Feels unstable", ["joint": 2]), ("Fine, or I skipped it", [:])])
        ],
        causes: [
            Cause(id: "tendon", title: "Kneecap tendon (jumper's knee)", plain: "The tendon under your kneecap gets more jumps and sprints than it's ready for.",
                  first: "Wall sit holds most days, fewer jumps, then slow heavy leg work. Expect months, not days."),
            Cause(id: "kneecap", title: "Kneecap pain (runner's knee)", plain: "The joint behind the kneecap is irritated, often from a sudden jump in load.",
                  first: "Stronger hips and thighs, smaller knee bends for now, fewer stairs and hills."),
            Cause(id: "band", title: "Outer band (IT band)", plain: "The long band on the outside gets irritated just above the knee, mostly by running.",
                  first: "Shorter runs, hip strength, and slightly quicker, shorter steps."),
            Cause(id: "joint", title: "Something inside the joint", plain: "Your answers point at the meniscus or a ligament. Only an examination can tell.",
                  first: "Skip twisting sports and have a physio test it.", needsPhysio: true)
        ])

    static let wrist = BodyCheck(
        area: .wrist,
        dangerSigns: ["You fell on it and pressing the hollow at the base of the thumb hurts", "It looks bent or swelled up fast", "You can't grip a glass"] + general,
        tests: [
            t("where", "Point with one finger", "Where is the worst spot?", [
                ("The back of the wrist", ["tendon": 2, "loose": 2]), ("The little-finger side", ["disc": 3]),
                ("The thumb side", ["thumb": 3]), ("It moves around", ["loose": 3])]),
            t("bend", "How far does it bend?", "Arm straight in front, use the other hand to bring your thumb towards your forearm.", [
                ("It touches my forearm easily", ["loose": 3]), ("It comes close", ["loose": 1]), ("Not even close", ["tendon": 1])]),
            t("push", "Push up from a chair", "Hands on the armrests, press yourself up.", [
                ("Hurts on the little-finger side", ["disc": 3]), ("Feels wobbly, or clicks", ["loose": 3, "disc": 1]),
                ("Aches on the back", ["tendon": 1, "loose": 1]), ("Fine", ["thumb": 1])]),
            t("thumb", "Thumb in fist", "Tuck your thumb inside your fist and tilt the hand towards your little finger, gently.", [
                ("Sharp on the thumb side", ["thumb": 3]), ("Pulls on the little-finger side", ["disc": 1]), ("Just a stretch", [:])]),
            t("resist", "Press up against your hand", "Palm down, wrist straight. Lift the hand while your other hand stops it.", [
                ("That's the pain", ["tendon": 3]), ("Weak or shaky, no pain", ["loose": 2]), ("Fine", [:])])
        ],
        causes: [
            Cause(id: "loose", title: "Too mobile, not enough support", plain: "The joint goes further than the muscles can control, so small tissues get pinched and pulled.",
                  first: "Strength instead of stretching: neutral wrist holds, forearm rotation, straight wrists on handles. Tape or a brace for long tennis days."),
            Cause(id: "tendon", title: "Overworked wrist tendons", plain: "The tendons on the back of the hand take every off-centre hit.",
                  first: "Holds first, then slow lowering with a light weight. Check your grip size and string tension."),
            Cause(id: "thumb", title: "Thumb tendons (De Quervain)", plain: "The two tendons to the thumb are irritated where they pass the wrist.",
                  first: "Rest from pinching and phone thumbs, a thumb brace for a while. See a physio if it isn't clearly better in 2 weeks."),
            Cause(id: "disc", title: "Little-finger side (TFCC)", plain: "The small cushion on that side hurts when you turn and lean on the wrist. Two-handed backhands can do it.",
                  first: "No weight on a bent wrist and no heavy topspin until a physio has tested it.", needsPhysio: true)
        ])

    static let shoulder = BodyCheck(
        area: .shoulder,
        dangerSigns: ["It popped out, or looks different from the other side", "You can't lift your arm at all after a fall", "Pain with chest tightness or shortness of breath: call 112"] + general,
        tests: [
            t("where", "Point with your hand", "Where is it?", [
                ("The outside of the upper arm", ["cuff": 3]), ("The front, in the groove", ["biceps": 3]),
                ("Right on top, on the bone", ["top": 3]), ("Deep inside", ["loose": 2])]),
            t("lift", "Lift your arm sideways", "Slowly, thumb up, all the way.", [
                ("Hurts halfway, less at the top", ["cuff": 3]), ("Hurts only at the very top", ["top": 2]),
                ("Feels like it could slip", ["loose": 3]), ("Fine", ["biceps": 1])]),
            t("rotate", "Push outwards", "Elbow at your side, bent 90°. Push the back of your hand into a wall.", [
                ("Painful or weak", ["cuff": 3]), ("Fine", ["top": 1, "biceps": 1])]),
            t("cross", "Arm across your chest", "Pull the straight arm across with the other hand.", [
                ("Hurts on top", ["top": 3]), ("Pulls at the back", [:]), ("Hurts at the front", ["biceps": 2])])
        ],
        causes: [
            Cause(id: "cuff", title: "Rotator cuff", plain: "The small muscles that brake your arm after a serve are tired or irritated.",
                  first: "Rotation holds, then slow band work. Fewer serves for two weeks, not zero movement."),
            Cause(id: "biceps", title: "Biceps tendon", plain: "The tendon at the front of the shoulder, often together with a tired cuff.",
                  first: "Less overhead and dips for now, then slow curls and cuff work."),
            Cause(id: "top", title: "Joint on top (AC joint)", plain: "The small joint between collarbone and shoulder blade.",
                  first: "Skip dips and wide pressing, press with a narrower grip."),
            Cause(id: "loose", title: "Loose shoulder", plain: "The joint moves more than your muscles control.",
                  first: "Strength in the middle range and no deep stretching. Let a physio check it first.", needsPhysio: true)
        ])

    static let elbow = BodyCheck(
        area: .elbow,
        dangerSigns: ["You can't straighten it after a fall", "It swelled up fast"] + general,
        tests: [
            t("where", "Point with one finger", "Where is it?", [("The outside bump", ["outer": 3]), ("The inside bump", ["inner": 3]), ("Behind the inside bump, with tingling", ["nerve": 3])]),
            t("grip", "Lift a chair", "Arm straight, palm down, lift a light chair by its back.", [("Hurts on the outside", ["outer": 3]), ("Hurts on the inside", ["inner": 1]), ("Fine", ["nerve": 1])]),
            t("bend", "Press the hand down", "Palm up, bend your wrist up against your other hand.", [("Hurts on the inside", ["inner": 3]), ("Fine", ["outer": 1])]),
            t("tingle", "Fingers", "Do your ring finger and little finger tingle?", [("Yes", ["nerve": 3]), ("No", [:])])
        ],
        causes: [
            Cause(id: "outer", title: "Tennis elbow", plain: "The tendons that lift your wrist are overloaded where they attach.",
                  first: "Wrist holds, then slow lowering. Softer strings, and hit the ball in front of you."),
            Cause(id: "inner", title: "Golfer's elbow", plain: "The same, on the inside: serves, topspin and pull-ups.",
                  first: "Holds with the palm up, fewer pull-ups and a neutral grip."),
            Cause(id: "nerve", title: "The nerve at the elbow", plain: "The nerve behind the inside bump is irritated.", first: "Don't lean on it or sleep on a bent arm, and see a doctor or physio.", needsPhysio: true)
        ])

    static let ankle = BodyCheck(
        area: .ankle,
        dangerSigns: ["You can't take four steps on it", "Pressing the back edge of either ankle bone hurts", "You felt a kick or pop in the Achilles, and can't stand on your toes"] + general,
        tests: [
            t("where", "Point with one finger", "Where is it?", [("The outside, below the bone", ["sprain": 3]), ("The Achilles, at the back", ["achilles": 3]), ("The front, in the crease", ["front": 3])]),
            t("morning", "First steps in the morning", "How are they?", [("Stiff for a few minutes, then fine", ["achilles": 3]), ("Fine", ["sprain": 1, "front": 1])]),
            t("knee", "Knee to the wall", "Heel down, push your knee forward over your toes.", [("Pinches at the front", ["front": 3]), ("Pulls at the back", ["achilles": 1]), ("Fine", ["sprain": 1])]),
            t("balance", "Stand on one leg, eyes closed", "10 seconds, near a wall.", [("Much worse than the other side", ["sprain": 3]), ("The same on both sides", ["achilles": 1, "front": 1])])
        ],
        causes: [
            Cause(id: "sprain", title: "Old or fresh sprain", plain: "The bands on the outside were stretched, and the ankle lost some of its reflexes.",
                  first: "Balance work every day, calf raises, and a brace for sport for a while."),
            Cause(id: "achilles", title: "Achilles tendon", plain: "The big tendon at the back gets more load than it's ready for.",
                  first: "Calf holds, then slow heavy calf raises. Fewer sprints and jumps."),
            Cause(id: "front", title: "Pinching at the front", plain: "The ankle doesn't bend far enough, so the front gets squeezed.",
                  first: "Ankle rocks before sport and heels slightly up in squats. Still pinching after 3 weeks? Physio.")
        ])

    static let lowerBack = BodyCheck(
        area: .lowerBack,
        dangerSigns: ["Trouble peeing, or numb between your legs: go to the emergency department now", "One or both legs are getting weaker", "It started with a hard fall"] + general,
        tests: [
            t("bend", "Bend forward", "Slowly, hands towards your feet.", [("That's the pain", ["bend": 3]), ("It shoots into my leg", ["nerve": 3]), ("It feels better", ["arch": 2])]),
            t("arch", "Lean back on one leg", "Stand on one leg and lean back gently. Then the other side.", [("Sharp, on one side", ["arch": 3]), ("Fine", ["bend": 1])]),
            t("sit", "Sitting", "How is half an hour on a chair?", [("Worse", ["bend": 3]), ("Better than standing", ["arch": 2]), ("My leg starts to hurt", ["nerve": 3])]),
            t("leg", "Where does it go?", "How far down?", [("Stays in the back", ["bend": 1, "arch": 1]), ("Below the knee", ["nerve": 3])])
        ],
        causes: [
            Cause(id: "bend", title: "Tired from bending and sitting", plain: "The most common kind of back pain. Unpleasant, rarely dangerous, usually better within weeks.",
                  first: "Keep walking and moving, dead bugs and hip thrusts, and get up every half hour."),
            Cause(id: "arch", title: "Irritated by arching", plain: "Leaning back and serving squeeze the back of the spine. In young players it can be a small stress injury in the bone.",
                  first: "Stop serves and heavy arching until a doctor or physio has looked at it.", needsPhysio: true),
            Cause(id: "nerve", title: "A nerve is involved", plain: "Pain down the leg usually means an irritated nerve.", first: "Stay gently active and see a doctor or physio.", needsPhysio: true)
        ])
}
