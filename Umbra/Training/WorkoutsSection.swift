import SwiftUI
import UmbraKit

/// Training → Workouts: how hard today can be → the guided gym workouts → your week → your plan. Umbra finds workouts by itself;
/// after one it may ask what it was, or what you trained in the gym.
/// Everything is on this page, so nothing hides in a menu behind a menu.
struct WorkoutsSection: View {
    @Environment(AppModel.self) private var model
    @State private var sport: PlannedSession?
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        let day = model.trainingToday
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                today(day)
                if let workout = model.workoutToAskAbout {
                    AskBlock(workout: workout) { editing = .existing(workout) }
                        .id(workout.id + workout.kind.rawValue)
                }
                GymBlock()
                WeekBlock(weeksAgo: 0, showsBars: true) { editing = .existing($0) }
                LastTrainedBlock()
                VStack(spacing: 0) {
                    NavigationLink(value: TrainingView.Route.weights) {
                        TrainingRow(symbol: "dumbbell", title: "Weights and records", detail: "Your sets, and what every muscle got this week", done: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("weights")
                    RowDivider()
                    GoalsBlock().padding(.top, model.weeklyGoals.isEmpty ? 0 : 28)
                }
                PlanBlock()
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .hidesBarOnScroll()
        .sheet(item: $sport) { session in
            SportSessionSheet(session: session, day: day)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
        .fullScreenCover(item: $editing) { target in
            ActivityEditorView(target: target) { editing = nil }
        }
    }

    // MARK: Today

    private func today(_ day: TrainingDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(day.headline)
                .font(.umbraWide(28))
                .foregroundStyle(Theme.paper)
                .accessibilityIdentifier("trainingHeadline")
            Text(day.advice)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .lineSpacing(3)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(day.sessions) { session in
                if let line = InjuryAdvice.sport(session.kind, injuries: model.activeInjuries) {
                    Label(line, systemImage: "cross.case")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // One at a time: the worst one first.
            if let injury = model.injuriesToCheck.first {
                InjuryCheckIn(injury: injury).padding(.top, 14)
            }
            // Only if you filled in a usual week. Warm-up and stretching are inside each session.
            if !model.weekPlan.isEmpty {
                VStack(spacing: 0) {
                    ForEach(day.sessions.filter { $0.kind != .rest }) { sessionRow($0) }
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
        }
    }

    @ViewBuilder
    private func sessionRow(_ session: PlannedSession) -> some View {
        let detail = session.workout?.subtitle ?? session.routine?.subtitle ?? "\(session.minutes) min"
        switch session.kind {
        case .gym:
            NavigationLink(value: TrainingView.Route.workout(session.workoutID ?? "full-athletic")) {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
            .accessibilityIdentifier("session-\(session.title)")
        case .mobility:
            NavigationLink(value: TrainingView.Route.routine(session.routineID ?? "full-body")) {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
        case .tennis, .volleyball:
            Button { sport = session } label: {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
            .accessibilityIdentifier("session-\(session.title)")
        case .rest:
            EmptyView()
        }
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
        .onAppear { if focus.isEmpty { focus = model.loggedFocus(for: workout) } }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var when: String {
        let day = workout.day(calendar: model.calendar) == model.today ? "Today" : "Yesterday"
        return "\(day), \(model.timeRange(workout.start, workout.end)) · \(TrainedWeek.length(workout.durationMinutes))"
    }
}

/// "Chest · 3 days ago", the longest ago first. Only for what you marked at least once.
private struct LastTrainedBlock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let times = model.lastTrained
        if !times.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("Last trained")
                    .font(.umbraWide(17, .semibold))
                    .foregroundStyle(Theme.paper)
                ForEach(times) { time in
                    HStack {
                        Text(time.focus.title).foregroundStyle(Theme.paper)
                        Spacer()
                        Text(time.text).foregroundStyle(Theme.mist)
                    }
                    .font(.umbraWide(15, .medium))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("last-\(time.focus.rawValue)")
                }
            }
        }
    }
}

// MARK: - Tennis and volleyball

private struct SportSessionSheet: View {
    let session: PlannedSession
    let day: TrainingDay
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: session.kind.symbol)
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.accent)
                    Text(session.title)
                        .font(.umbraWide(22))
                        .foregroundStyle(Theme.paper)
                }
                Text(session.kind == .tennis
                     ? "Warm up for 8 minutes first: it switches on the shoulder and hips. Stretch after, while you're still warm."
                     : "Warm up with easy jumps first, so the knees and ankles are ready. Stretch after, while you're still warm.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    if let warmUp = day.warmUp {
                        NavigationLink { RoutineDetailView(routine: warmUp).toolbar(.hidden, for: .navigationBar) } label: {
                            TrainingRow(symbol: "flame", title: warmUp.title, detail: warmUp.lengthText, done: false)
                        }
                        RowDivider()
                    }
                    if let coolDown = day.coolDown {
                        NavigationLink { RoutineDetailView(routine: coolDown).toolbar(.hidden, for: .navigationBar) } label: {
                            TrainingRow(symbol: "figure.cooldown", title: coolDown.title, detail: coolDown.lengthText, done: false)
                        }
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    model.markSportDone(session)
                    dismiss()
                } label: {
                    Text(model.isDone(session) ? "Done today" : "I played \(session.minutes) min")
                        .font(.umbraWide(15, .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(model.isDone(session) ? Theme.mist : Theme.accent, in: Capsule())
                }
                .disabled(model.isDone(session))
                .accessibilityIdentifier("sportDone")
            }
            .padding(24)
            .background(Theme.card.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
