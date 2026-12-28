import Foundation

/// Checked answers for the risky questions: emergencies, medicine and amounts. The app gives these word for word,
/// no model is asked. Checked against NHS, NIH, Mayo Clinic, EFSA and WHO pages (Dec 2026); no doctor has read them.
public enum CoachSure {
    public static func answer(_ message: String) -> String? {
        let text = message.lowercased().plainApostrophes
        if text.hasMatch(#"\b(shopping|list|alarm|recipe)\b"#) { return nil }
        // Emergencies first, and for every kind of message. First match wins.
        if let found = urgent.first(where: { text.hasMatch($0.pattern) }) { return found.answer }
        if let found = maxHeartRate(text) ?? calories(text) { return found }
        // How long something works is a different question than how much you may take.
        if text.hasMatch(#"how long (does|do|is|will) .*(stay|last|work)|half.?life"#) { return nil }
        let isQuestion = text.contains("?") || text.hasMatch(#"^(what|how|is|can|should|when|do|does)\b"#)
        let asksAmount = text.hasMatch(#"how (much|many|often|long|hot|high)|\bmax|most|limit|safe|dose|dosage|too much|\bneed\b|okay|\bok\b|recommended|healthy|normal|good|\bbad\b|best time|should|when|can i"#)
        guard isQuestion, asksAmount else { return nil }
        return amounts.first { text.hasMatch($0.pattern) }?.answer
    }

    private typealias Fixed = (pattern: String, answer: String)

    private static let heatstroke = "Heatstroke is an emergency: call an ambulance now. Move them to a cool place, take off extra clothes, and cool them with cold water and a fan until help comes."

    private static let urgent: [Fixed] = [
        (#"(collaps|faint|pass(ed)? out|confus|unconscious).*\b(heat|sun|hot)\b|\b(heat|sun|hot)\b.*(collaps|faint|pass(ed)? out|confus|unconscious)"#, heatstroke),
        (#"heat ?stroke|sun ?stroke"#, heatstroke),
        (#"heat exhaustion|overheat(ed|ing)?\b"#,
         "Lie down in a cool place, drink water and cool your skin. If it isn't better in 30 minutes, or there is confusion, fast breathing or fainting, call an ambulance."),
        (#"\bchest (pain|pains|hurts|tightness|pressure)|pain in (my|the|your) chest|tight(ness)? (in my )?chest|chest (is|feels) tight"#,
         "Stop now. Chest pain can be your heart: if it is strong, lasts more than a few minutes, spreads to your arm or jaw, or you feel sick or short of breath, call an ambulance. If it passes, see a doctor before you train again."),
        (#"\b(faint(ed|ing)?|passed out|pass out|black(ed)? out|collapsed)\b"#,
         "Stop training and lie down with your legs raised. Call an ambulance if it happened during exercise, if they don't wake up within a minute, or if there is chest pain. Fainting always needs a doctor when it happens during sport."),
        (#"concussion|(hit|knock(ed)?|bang(ed)?|blow to|landed on)( \w+)?( (on|in|to))?( (my|his|her|the|your|their))? head\b(?!band|phone)"#,
         "Signs of a concussion: headache, dizziness, sickness, confusion or memory gaps. Stop playing at once and see a doctor the same day. Call an ambulance for vomiting, confusion, a seizure, a bad headache that gets worse, or someone who is hard to wake. Rest 24 to 48 hours, then build up in steps. No matches or contact sport for at least 3 weeks, and only when a doctor says so."),
        (#"allergic reaction|anaphyla|(throat|tongue|face) (is )?swell"#,
         "Swelling of the face or throat, or trouble breathing, is an emergency: call an ambulance now, and use an adrenaline pen if there is one."),
        (#"nose ?bleed|nose (is |keeps |won't stop )?bleed"#,
         "Sit down and lean forward. Pinch the soft part of your nose for 10 to 15 minutes and breathe through your mouth. Still bleeding after that, or after a hit to the head? Go to the emergency room.")
    ]

    private static let amounts: [Fixed] = [
        (#"paracetamol|acetaminophen|tylenol"#,
         "At most 4 grams in 24 hours for a healthy adult, so 8 tablets of 500 mg, with at least 4 hours between doses. Many cold medicines also have it in them, so count those too. Took more? Get medical help right away, even if you feel fine."),
        (#"ibuprofen|advil|nurofen"#,
         "Without a prescription: at most 1,200 mg in 24 hours, so 400 mg three times, with food. Better not right before or during hard sport. Ask a pharmacist first if you have stomach, kidney, heart or asthma problems, or you're pregnant."),
        (#"vitamin d\b"#, "Most adults need 600 to 800 IU a day. Don't take more than 4,000 IU a day unless your doctor says so."),
        (#"creatine"#, "3 to 5 grams of creatine a day is enough, at any time of day. It's safe and well studied for healthy adults. Kidney problems? Ask your doctor first."),
        (#"caffeine|energy drink"#,
         "Up to 400 mg of caffeine a day is fine for most healthy adults, about 4 cups of coffee. Skip it in the last 6 hours before bed. Teenagers need less, and at most 200 mg a day when pregnant."),
        (#"\biron (pill|tablet|supplement)"#, "Only after a blood test. Too much iron can be harmful, so ask your doctor first."),
        (#"\bfever\b"#,
         "Don't train with a fever: rest and drink enough. See a doctor from 39.4 °C (103 °F), or if it lasts more than 3 days. Get help right away for a stiff neck, confusion, or trouble breathing."),
        (#"blood pressure"#, "About 120 over 80 is normal. If it is often 140 over 90 or higher, see your doctor. At 180 over 120 or more, get help right away."),
        (#"\bzinc\b"#, "Adults need about 8 to 11 mg of zinc a day, and most get that from food."),
        (#"vitamin c\b"#, "About 75 to 90 mg a day. Fruit and vegetables usually give you enough."),
        (#"\bsalt\b|\bsodium\b"#, "At most 5 to 6 grams of salt a day, about one teaspoon, with the salt already in your food counted."),
        (#"\bfib(re|er)\b"#, "About 25 to 35 grams a day, from whole grains, beans, fruit and vegetables.")
    ]

    /// "Max heart rate at 23?" is a sum, so the app does it.
    private static func maxHeartRate(_ text: String) -> String? {
        guard !text.hasMatch(#"\b\d\d (minutes|min|days|weeks)"#),
              let found = text.range(of: #"max(imum|imal)? (heart ?rate|hr|pulse)\b.*?\b\d\d\b"#, options: .regularExpression),
              let age = Int(text[found].suffix(2)) else { return nil }
        return "About \(220 - age): that is 220 minus the age. It's a rough guess, your own can be 10 higher or lower."
    }

    private static func calories(_ text: String) -> String? {
        let perGram = ["fat": 9, "protein": 4, "carb": 4, "carbs": 4, "carbohydrate": 4, "carbohydrates": 4, "sugar": 4, "alcohol": 7]
        guard let found = text.range(of: #"calories (are |is )?(there )?in (a|one|1) gram of \w+"#, options: .regularExpression),
              let food = text[found].split(separator: " ").last.map(String.init), let value = perGram[food] else { return nil }
        return "\(food.capitalized): about \(value) calories per gram."
    }
}
