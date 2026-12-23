import SwiftUI
import UmbraKit

/// Your usual week, as a plain list. Optional: without it you just log what you do.
struct WeekPlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing: EditingDay?

    private struct EditingDay: Identifiable {
        let weekday: Int
        var id: Int { weekday }
    }

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "USUAL WEEK") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Tap a day to say what you usually do. Umbra adjusts it to your recovery and picks the warm-up.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 0) {
                        ForEach(1...7, id: \.self) { weekday in
                            row(weekday)
                            if weekday < 7 { RowDivider() }
                        }
                    }
                    if model.weekPlan.isEmpty {
                        Button("Start from a suggestion") { withAnimation(.snappy) { model.weekPlan = .starter } }
                            .font(.umbraWide(14, .semibold))
                            .foregroundStyle(Theme.accent)
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("useSuggestedWeek")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(item: $editing) { day in
            DayEditorSheet(weekday: day.weekday)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }

    private func row(_ weekday: Int) -> some View {
        let sessions = model.weekPlan.sessions(on: weekday)
        return Button { editing = EditingDay(weekday: weekday) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(WeekPlan.name(weekday))
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(weekday == model.todayWeekday ? Theme.accent : Theme.paper)
                    .frame(width: 112, alignment: .leading)
                Text(sessions.isEmpty ? "Free" : sessions.map(\.title).joined(separator: " + "))
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(sessions.isEmpty ? Theme.mist.opacity(0.6) : Theme.mist)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 17)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weekday-\(weekday)")
    }
}

// MARK: - One day

private struct DayEditorSheet: View {
    let weekday: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        let sessions = model.weekPlan.sessions(on: weekday)
        VStack(alignment: .leading, spacing: 18) {
            Text(WeekPlan.name(weekday))
                .font(.umbraWide(22))
                .foregroundStyle(Theme.paper)
                .padding(.top, 8)

            VStack(spacing: 0) {
                if sessions.isEmpty {
                    Text("Nothing planned.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                }
                ForEach(sessions) { session in
                    HStack(spacing: 14) {
                        Image(systemName: session.kind.symbol)
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.title)
                                .font(.umbraWide(15, .semibold))
                                .foregroundStyle(Theme.paper)
                            if session.kind != .rest {
                                Text("\(session.minutes) min")
                                    .font(.umbraWide(13, .medium))
                                    .foregroundStyle(Theme.mist)
                            }
                        }
                        Spacer()
                        Button {
                            withAnimation(.snappy) { model.removeSession(session.id, on: weekday) }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.mist)
                                .frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Remove \(session.title)")
                    }
                    .padding(.vertical, 10)
                    RowDivider()
                }
            }

            Menu {
                Menu("Gym") {
                    ForEach(TrainingLibrary.workouts) { workout in
                        Button(workout.title) { add(PlannedSession(kind: .gym, workoutID: workout.id)) }
                    }
                }
                Menu("Tennis") {
                    ForEach([60, 90, 120, 150], id: \.self) { minutes in
                        Button("\(minutes) min") { add(PlannedSession(kind: .tennis, minutes: minutes)) }
                    }
                }
                Menu("Volleyball") {
                    ForEach([60, 90, 120], id: \.self) { minutes in
                        Button("\(minutes) min") { add(PlannedSession(kind: .volleyball, minutes: minutes)) }
                    }
                }
                Menu("Stretch & mobility") {
                    ForEach(StretchLibrary.browsable) { routine in
                        Button("\(routine.title) · \(routine.lengthText)") { add(PlannedSession(kind: .mobility, routineID: routine.id)) }
                    }
                }
                Button("Rest day") { add(PlannedSession(kind: .rest)) }
            } label: {
                Text(sessions.isEmpty ? "Choose a session" : "Choose another")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityIdentifier("addSession")
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    private func add(_ session: PlannedSession) {
        withAnimation(.snappy) { model.addSession(session, on: weekday) }
    }
}
