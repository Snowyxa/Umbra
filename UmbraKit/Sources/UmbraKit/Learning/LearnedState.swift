import Foundation

/// The "What Umbra learned" page: one line for each thing that becomes yours.
public struct LearnedState: Equatable, Sendable {
    public struct Item: Equatable, Sendable, Identifiable {
        public var title: String
        public var value: String
        public var note: String
        public var id: String { title }
    }

    public var items: [Item]

    /// `history`: the last 30 days, today included.
    public static func make(history: [DaySummary], journal: Journal, standardSleepNeed: Double, uses24Hour: Bool,
                            calendar: Calendar) -> LearnedState {
        let newestFirst = history.sorted { $0.day > $1.day }
        return LearnedState(items: [
            sleepNeed(newestFirst, standard: standardSleepNeed),
            sleepTimes(newestFirst, uses24Hour: uses24Hour, calendar: calendar),
            strain(newestFirst),
            recovery(newestFirst, journal: journal),
            habits(newestFirst, journal: journal)
        ])
    }

    private static func learning(_ count: Int, of needed: Int, _ what: String) -> String {
        "Still learning: \(min(count, needed)) of \(needed) \(what)."
    }

    private static func sleepNeed(_ history: [DaySummary], standard: Double) -> Item {
        let need = PersonalSleep.need(history, standard: standard)
        let nights = PersonalSleep.nights(history)
        let note: String
        if nights.count < PersonalSleep.minimumNights {
            note = learning(nights.count, of: PersonalSleep.minimumNights, "nights")
        } else if PersonalSleep.usualRestedNight(nights) == nil {
            note = "Your nights don't show a clear pattern yet."
        } else {
            note = "From the nights your heart came out rested."
        }
        return Item(title: "Sleep you need", value: Insights.duration(need), note: note)
    }

    private static func sleepTimes(_ history: [DaySummary], uses24Hour: Bool, calendar: Calendar) -> Item {
        guard let habits = SleepHabits.learn(history, calendar: calendar) else {
            let nights = history.filter { !$0.isDemo && ($0.sleep?.inBedMinutes ?? 0) >= 180 }.count
            return Item(title: "When you sleep", value: Format.missing,
                        note: learning(nights, of: SleepHabits.minimumNights, "nights"))
        }
        func clock(_ afterSix: Int) -> String {
            let minute = (afterSix + SleepHabits.zeroHour) % 1440
            let hour = minute / 60, rest = minute % 60
            if uses24Hour { return String(format: "%02d:%02d", hour, rest) }
            return String(format: "%d:%02d", hour % 12 == 0 ? 12 : hour % 12, rest) + (hour < 12 ? " AM" : " PM")
        }
        return Item(title: "When you sleep", value: "\(clock(habits.bed)) – \(clock(habits.wake))",
                    note: "Naps and nights are told apart by your hours.")
    }

    private static func strain(_ history: [DaySummary]) -> Item {
        let days = StrainCapacity.bouncedBack(history).count
        guard days >= StrainCapacity.minimumDays else {
            return Item(title: "Strain that suits you", value: Format.missing,
                        note: learning(days, of: StrainCapacity.minimumDays, "good mornings"))
        }
        let shift = Int(StrainCapacity.shift(history))
        let value = shift == 0 ? "Average" : "\(abs(shift)) \(shift > 0 ? "higher" : "lower")"
        return Item(title: "Strain that suits you", value: value,
                    note: "Your daily target follows the days you bounced back from.")
    }

    private static func recovery(_ history: [DaySummary], journal: Journal) -> Item {
        let answers = RecoveryMix.answers(history, journal: journal).count
        guard answers >= RecoveryMix.minimumAnswers else {
            return Item(title: "What tells how you feel", value: Format.missing,
                        note: learning(answers, of: RecoveryMix.minimumAnswers, "morning check-ins"))
        }
        guard let strongest = RecoveryMix.strongest(history, journal: journal) else {
            return Item(title: "What tells how you feel", value: "No clear one",
                        note: "Recovery keeps its usual mix.")
        }
        return Item(title: "What tells how you feel", value: strongest, note: "It counts a bit more in your Recovery.")
    }

    private static func habits(_ history: [DaySummary], journal: Journal) -> Item {
        let effects = journal.effects(history)
        guard !effects.isEmpty else {
            return Item(title: "Your habits", value: Format.missing,
                        note: "Shows once something has \(Journal.minimumDays) mornings with it and \(Journal.minimumDays) without, and makes a difference.")
        }
        let lines = effects.map { "\($0.habit.title): recovery \(Int(abs($0.difference))) \($0.difference > 0 ? "higher" : "lower")" }
        return Item(title: "Your habits", value: "\(effects.count) found",
                    note: lines.joined(separator: "\n") + "\nIt happened together, which is not proof.")
    }
}
