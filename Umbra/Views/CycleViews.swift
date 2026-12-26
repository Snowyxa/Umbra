import SwiftUI
import UmbraKit

/// Health → Cycle, when it's switched on: the day, the phase and the next period.
struct CycleCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let status = model.cycle.status(on: model.today, calendar: model.calendar)
        HStack(spacing: 12) {
            Image(systemName: "circle.dotted").font(.system(size: 17)).foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("CYCLE").umbraLabelStyle()
                Text(status.map { "Day \($0.day) · \($0.phase.title)" } ?? "Tap to add your last period")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.paper)
            }
            Spacer()
            Chevron()
        }
        .umbraCard()
    }
}

struct CycleView: View {
    @Environment(AppModel.self) private var model
    @State private var date = Date()

    var body: some View {
        let calendar = model.calendar
        DetailPage(title: "CYCLE", closeID: "closeCycle") {
            VStack(alignment: .leading, spacing: 26) {
                if let status = model.cycle.status(on: model.today, calendar: calendar) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Day \(status.day)").font(.umbraNumber(44)).foregroundStyle(Theme.paper)
                            .accessibilityIdentifier("cycleDay")
                        Text(status.phase.title).font(.umbraWide(17, .semibold)).foregroundStyle(Theme.accent)
                        Text(status.phase.advice).font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let next = status.next {
                        ProfileRow(title: "Next period, about") { value(next.startDate(in: calendar).formatted(.dateTime.day().month())) }
                    } else {
                        Text("The next date shows after two whole cycles.").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    }
                    if let warmer = model.cycle.warmerAfterOvulation(model.history(before: model.today, days: 180), calendar: calendar) {
                        ProfileRow(title: "Skin after ovulation") { value(String(format: "%+.1f °C", warmer)) }
                    }
                }
                ProfileSection(title: "FIRST DAY OF YOUR PERIOD") {
                    DatePicker("Day", selection: $date, in: ...model.today.startDate(in: calendar).addingTimeInterval(86_399), displayedComponents: .date)
                        .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                        .colorScheme(Theme.colorScheme)
                        .padding(.vertical, 12)
                    let day = DayKey(date, calendar: calendar)
                    Button(model.cycle.starts.contains(day) ? "Remove this day" : "Save") {
                        withAnimation(.snappy) { model.cycle.toggle(day, calendar: calendar) }
                    }
                    .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("saveCycle")
                }
                if !model.cycle.starts.isEmpty {
                    ProfileSection(title: "SAVED") {
                        ForEach(model.cycle.starts.suffix(12).reversed(), id: \.self) { start in
                            ProfileRow(title: start.startDate(in: calendar).formatted(.dateTime.day().month().year())) { EmptyView() }
                            RowDivider()
                        }
                    }
                }
                Text("An estimate from your dates. Not for birth control, not medical advice.").settingNote()
            }
            .onAppear { date = model.today.startDate(in: calendar) }
        }
    }

    private func value(_ text: String) -> some View {
        Text(text).font(.umbraWide(15, .medium)).foregroundStyle(Theme.mist)
    }
}

/// Which habits the check-in asks. Umbra compares your recovery with and without each of them.
struct HabitPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("What to ask").font(.umbraWide(18, .semibold)).foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }.font(.umbraWide(16, .semibold)).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("habitsDone")
            }
            Text("Pick what you want to follow. After 5 mornings with and 5 without, you see what it does to your recovery.")
                .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Chips(items: Habit.allCases, isOn: { model.settings.journalHabits.contains($0) }, title: \.title) { habit in
                    // Kept in the order of the list, so the card doesn't shuffle.
                    var chosen = Set(model.settings.journalHabits)
                    chosen.toggle(habit)
                    if !chosen.isEmpty { model.settings.journalHabits = Habit.allCases.filter(chosen.contains) }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
    }
}
