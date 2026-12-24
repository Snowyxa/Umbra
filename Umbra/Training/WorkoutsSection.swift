import SwiftUI
import UmbraKit

/// Training → Workouts: a logbook. How hard today can be → one button to log → your week.
/// Guided gym, your usual week and the setup are one tap away in GymAndPlanView.
struct WorkoutsSection: View {
    @Environment(AppModel.self) private var model
    @State private var sport: PlannedSession?
    @State private var logging = false
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        let day = model.trainingToday
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                today(day)
                logButton
                WeekBlock(weeksAgo: 0, showsBars: true) { editing = .existing($0) }
                more
            }
            .padding(.horizontal, 20)
            .padding(.top, 32)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $logging) {
            LogWorkoutSheet(kinds: model.workoutKinds)
                .presentationDetents([.fraction(0.72), .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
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

    // MARK: Log

    private var logButton: some View {
        Button { logging = true } label: {
            Text("Log a workout")
                .font(.umbraWide(16, .semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Theme.accent, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("logWorkout")
    }

    // MARK: The rest, one tap away

    private var more: some View {
        VStack(spacing: 0) {
            NavigationLink(value: TrainingView.Route.cardio) {
                TrainingRow(symbol: "lungs", title: "VO₂ max", detail: model.cardioPlan.value.map { "\($0) · how to raise it" } ?? "Calibrating: \(model.cardioPlan.calibration.text) · how to raise it", done: false)
            }
            .accessibilityIdentifier("vo2max")
            RowDivider()
            NavigationLink(value: TrainingView.Route.logbook) {
                TrainingRow(symbol: "book.closed", title: "Logbook", detail: "Earlier weeks", done: false)
            }
            .accessibilityIdentifier("logbook")
            RowDivider()
            NavigationLink(value: TrainingView.Route.gym) {
                TrainingRow(symbol: "dumbbell", title: "Gym and plan", detail: "Guided workouts, your usual week, exercises", done: false)
            }
            .accessibilityIdentifier("gymAndPlan")
        }
        .buttonStyle(.plain)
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
