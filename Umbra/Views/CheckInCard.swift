import SwiftUI
import UmbraKit

/// The morning check-in on Home: tap how you feel and what last evening was like. No menus, no save button,
/// and it's gone for the day when you're done.
struct CheckInCard: View {
    @Environment(AppModel.self) private var model
    let day: DayKey
    /// Open until Done, also after the last answer: there may be more than one thing to tap.
    @State private var isOpen: Bool?
    @State private var choosing = false

    private var habits: [Habit] { model.settings.journalHabits }
    private var entry: Journal.Entry { model.journal[day] }

    var body: some View {
        if isOpen ?? !entry.isDone {
            questions.umbraCard()
        }
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HOW DO YOU FEEL?").umbraLabelStyle()
            HStack(spacing: 8) {
                ForEach(Feeling.allCases, id: \.self) { feeling in
                    Chip(title: feeling.title, isOn: entry.feeling == feeling, id: "feeling-\(feeling.title)") {
                        model.journal[day].feeling = feeling
                        isOpen = true
                    }
                }
            }

            HStack {
                Text("YESTERDAY").umbraLabelStyle()
                Spacer()
                Button("Choose") { choosing = true }
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("chooseHabits")
            }
            .padding(.top, 4)
            .sheet(isPresented: $choosing) {
                HabitPicker()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(Theme.card)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                ForEach(habits, id: \.self) { habit in
                    Chip(title: habit.title, isOn: entry.habits?.contains(habit) == true, id: "habit-\(habit.rawValue)") {
                        model.journal.toggle(habit, on: day, asked: habits)
                        isOpen = true
                    }
                }
                Chip(title: "Nothing special", isOn: entry.habits?.isEmpty == true, id: "habit-none") {
                    model.journal.answer([], on: day, asked: habits)
                    isOpen = true
                }
            }

            if entry.isDone {
                Button("Done") { withAnimation(.snappy(duration: 0.25)) { isOpen = false } }
                    .font(.umbraWide(14))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .accessibilityIdentifier("checkInDone")
            }
        }
    }
}
