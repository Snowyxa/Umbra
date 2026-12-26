import SwiftUI
import UmbraKit

/// Training → Workouts: your next gym day with one button → your week → the guided gym workouts.
/// Umbra finds workouts by itself; after one it may ask what it was, or what you trained in the gym.
struct WorkoutsSection: View {
    @Environment(AppModel.self) private var model
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                VStack(alignment: .leading, spacing: 20) {
                    NextUpBlock()
                    injuries
                }
                if let workout = model.workoutToAskAbout {
                    AskBlock(workout: workout) { editing = .existing(workout) }
                        .id(workout.id + workout.kind.rawValue)
                }
                WeekBlock(weeksAgo: 0, showsBars: true) { editing = .existing($0) }
                GymBlock()
                PlanBlock()
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .hidesBarOnScroll()
        .onAppear { model.finishOldGym() }
        .fullScreenCover(item: $editing) { target in
            ActivityEditorView(target: target) { editing = nil }
        }
    }

    @ViewBuilder
    private var injuries: some View {
        ForEach(model.trainingToday.sessions) { session in
            if let line = InjuryAdvice.sport(session.kind, injuries: model.activeInjuries) {
                Label(line, systemImage: "cross.case")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // One at a time: the worst one first.
        if let injury = model.injuriesToCheck.first { InjuryCheckIn(injury: injury) }
    }
}

// MARK: - After a workout

/// "What was this workout?" when Umbra isn't sure, and "What did you train?" after the gym. One question at a time.
private struct AskBlock: View {
    let workout: ActivitySummary
    /// Opens the workout, to pick another activity or fix the times.
    let edit: () -> Void
    @State private var focus: Set<GymFocus> = []
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(workout.kind.isLifting ? "What did you train?" : "What was this workout?")
                    .font(.umbraWide(17, .semibold))
                    .foregroundStyle(Theme.paper)
                    .accessibilityIdentifier("workoutQuestion")
                Text(when)
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
            }
            if workout.kind.isLifting {
                Chips(items: GymFocus.allCases, isOn: focus.contains, title: \.title) { focus.toggle($0) }
                if !focus.isEmpty {
                    Button { withAnimation(.snappy) { model.mark(workout, GymFocus.allCases.filter(focus.contains)) } } label: {
                        Text("Save")
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(Theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("saveFocus")
                }
            } else {
                Chips(items: model.guesses(for: workout), isOn: { _ in false }, title: \.logTitle) { model.name(workout, $0) }
                Button("Something else", action: edit)
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("nameWorkout")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var when: String {
        let day = workout.day(calendar: model.calendar) == model.today ? "Today" : "Yesterday"
        return "\(day), \(model.timeRange(workout.start, workout.end)) · \(TrainedWeek.length(workout.durationMinutes))"
    }
}
