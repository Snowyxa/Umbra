import SwiftUI
import UmbraKit

/// A gym session: warm-up, the exercises in order (tap a set when it's done), then the stretch.
struct WorkoutView: View {
    let workout: Workout
    let day: TrainingDay
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// Fixed when you open it, so a move doesn't change under your hands when you say it was easy.
    @State private var moves: [SessionMove] = []
    @State private var changes: [String: TrainingProgress.Change] = [:]
    @State private var feelings: [String: MoveFeeling] = [:]
    @State private var doneSets: [String: Int] = [:]
    @State private var startedAt: Date?
    @State private var finished = false

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: workout.isRecovery ? "RECOVERY" : "GYM") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(workout.title)
                            .font(.umbraWide(26))
                            .foregroundStyle(Theme.paper)
                        Text("\(workout.subtitle) · about \(SessionBuilder.minutes(moves)) min")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                        if !workout.isRecovery, day.intensity == .push || day.intensity == .easy {
                            Text(day.intensity == .push
                                 ? "Recovery is high: add a little weight or one extra set on the strength moves."
                                 : "Recovery is low: light weights, perfect form, stop well before you tire.")
                                .font(.umbraWide(14, .medium))
                                .foregroundStyle(day.intensity == .push ? Theme.accent : Theme.crimson)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(spacing: 0) {
                        if let warmUp = StretchLibrary.routine(workout.warmUpID) {
                            NavigationLink { RoutineDetailView(routine: warmUp).toolbar(.hidden, for: .navigationBar) } label: {
                                TrainingRow(symbol: "flame", title: "Warm up first", detail: "\(warmUp.title) · \(warmUp.lengthText)", done: false)
                            }
                            .buttonStyle(.plain)
                            RowDivider()
                        }
                        ForEach(moves) { move in
                            let movement = move.movement
                            MovementRow(movement: movement, note: move.note, done: Binding(
                                get: { doneSets[movement.id] ?? 0 },
                                set: { value in
                                    if startedAt == nil { startedAt = Date() }
                                    doneSets[movement.id] = value
                                }))
                            if let lift = LiftLibrary.lift(movement.id), (doneSets[movement.id] ?? 0) < movement.sets {
                                SetEntry(lift: lift, rest: movement.restSeconds) {
                                    if startedAt == nil { startedAt = Date() }
                                    withAnimation(.snappy) { doneSets[movement.id, default: 0] += 1 }
                                }
                                .padding(.bottom, 14)
                            }
                            if (doneSets[movement.id] ?? 0) >= movement.sets {
                                FeelingRow(feeling: feelings[movement.id], change: changes[movement.id]) { feeling in
                                    feelings[movement.id] = feeling
                                    changes[movement.id] = model.felt(feeling, on: movement.id)
                                }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                            RowDivider()
                        }
                        if let coolDown = StretchLibrary.routine(workout.coolDownID) {
                            NavigationLink { RoutineDetailView(routine: coolDown).toolbar(.hidden, for: .navigationBar) } label: {
                                TrainingRow(symbol: "figure.cooldown", title: "Stretch after", detail: "\(coolDown.title) · \(coolDown.lengthText)", done: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    finishButton
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear { if moves.isEmpty { moves = model.session(for: workout) } }
    }

    private var finishButton: some View {
        let total = moves.reduce(0) { $0 + $1.movement.sets }
        let done = doneSets.values.reduce(0, +)
        return Button {
                model.finishWorkout(workout, startedAt: startedAt ?? Date().addingTimeInterval(-Double(workout.minutes) * 60))
                finished = true
            } label: {
                Text(finished ? "Saved to your day" : done == 0 ? "Finish workout" : "Finish workout · \(done)/\(total) sets")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(finished ? Theme.mist : Theme.accent, in: Capsule())
            }
            .disabled(finished)
            .accessibilityIdentifier("finishWorkout")
    }
}

/// "How was it?" once a move is done. The answer decides the next step.
private struct FeelingRow: View {
    let feeling: MoveFeeling?
    let change: TrainingProgress.Change?
    let pick: (MoveFeeling) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let feeling {
                Text(answer(feeling))
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(feeling == .pain ? Theme.amber : Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: 8) {
                    ForEach(MoveFeeling.allCases, id: \.self) { choice in
                        Button { withAnimation(.snappy) { pick(choice) } } label: {
                            Text(choice.title)
                                .font(.umbraWide(13, .semibold))
                                .foregroundStyle(Theme.paper)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Theme.cardRaised, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("feeling-\(choice.rawValue)")
                    }
                }
            }
        }
        .padding(.bottom, 14)
    }

    private func answer(_ feeling: MoveFeeling) -> String {
        let next = change?.text
        switch feeling {
        case .easy: return next ?? "Noted. Easy again next time? Then you move up."
        case .good: return "Good. Same again next time."
        case .hard: return next ?? "Noted. Same step next time, take more rest."
        case .pain: return "Stop this one for today. " + (next ?? (model.settings.injuriesEnabled ? "Log it under Injuries, so Umbra works around it." : "Still sore in a few days? Have it looked at."))
        }
    }
}

/// One exercise: its figure, name and dose; tap for how and why, and to see it move when that helps; tap the dots as you finish each set.
struct MovementRow: View {
    let movement: Movement
    /// Why it's here when it isn't the usual move ("Instead of box jump").
    var note: String?
    @Binding var done: Int
    /// The set dots, only during a workout.
    var showsSets = true
    @State private var open = false

    init(movement: Movement, note: String? = nil, done: Binding<Int> = .constant(0), showsSets: Bool = true) {
        self.movement = movement
        self.note = note
        _done = done
        self.showsSets = showsSets
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 14) {
                    if !open {
                        FigureView(movement)
                            .frame(width: 64, height: 64)
                            .transition(.opacity)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(movement.name)
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text("\(movement.dose) · rest \(movement.restSeconds) s · \(movement.category.rawValue)")
                            .font(.umbraWide(13, .medium))
                            .foregroundStyle(Theme.mist)
                        if let note {
                            Text(note).font(.umbraWide(12, .semibold)).foregroundStyle(Theme.accent)
                        }
                    }
                    Spacer()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.mist.opacity(0.6))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("movement-\(movement.id)")

            if open {
                VStack(alignment: .leading, spacing: 8) {
                    FigureView(movement, moves: true)
                        .frame(maxWidth: .infinity)
                        .frame(height: 240)
                        .padding(.vertical, 6)
                    HowLine(label: "WORKS", text: movement.areas.map(\.title).joined(separator: " · "))
                    HowLine(label: "HOW", text: movement.how)
                    HowLine(label: "WHY", text: movement.why)
                }
                .transition(.opacity)
            }

            // One dot per set: tap the next one when a set is done, tap the last again to undo.
            if showsSets {
            HStack(spacing: 10) {
                ForEach(0..<movement.sets, id: \.self) { set in
                    Button {
                        if set >= done { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                        withAnimation(.snappy) { done = set < done ? set : set + 1 }
                    } label: {
                        Circle()
                            .fill(set < done ? Theme.accent : Color.clear)
                            .overlay(Circle().stroke(set < done ? Theme.accent : Theme.hairline, lineWidth: 1.5))
                            .frame(width: 26, height: 26)
                            .overlay(Text("\(set + 1)").font(.umbraWide(11, .semibold)).foregroundStyle(set < done ? Theme.ink : Theme.mist))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Set \(set + 1)\(set < done ? ", done" : "")")
                }
            }
            .padding(.leading, open ? 0 : 78)
            }
        }
        .padding(.vertical, 14)
    }
}

/// Every athletic exercise, by category.
struct MovementLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "EXERCISES") { dismiss() }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    Text("Power first while you're fresh, then strength, then tendons and joints. Built for tennis and volleyball: jumping, landing, rotation and overhead hitting.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 0) {
                        TrainingTitle("MORE WORKOUTS")
                        ForEach(TrainingLibrary.more) { workout in
                            NavigationLink(value: TrainingView.Route.workout(workout.id)) {
                                TrainingRow(symbol: workout.symbol, title: workout.title, detail: workout.subtitle, done: false)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("workout-\(workout.id)")
                            RowDivider()
                        }
                    }
                    ForEach(Movement.Category.allCases, id: \.self) { category in
                        VStack(alignment: .leading, spacing: 0) {
                            TrainingTitle(category.rawValue.uppercased())
                            ForEach(TrainingLibrary.movements.filter { $0.category == category }) { movement in
                                MovementRow(movement: movement, showsSets: false)
                                RowDivider()
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}
