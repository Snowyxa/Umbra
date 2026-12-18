import SwiftUI
import UmbraKit

/// A gym session: warm-up, the exercises in order (tap a set when it's done), then the stretch.
struct WorkoutView: View {
    let workout: Workout
    let day: TrainingDay
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var doneSets: [String: Int] = [:]
    @State private var startedAt: Date?
    @State private var finished = false

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "GYM") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(workout.title)
                            .font(.umbraWide(26))
                            .foregroundStyle(Theme.paper)
                        Text("\(workout.subtitle) · about \(workout.minutes) min")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                        if day.intensity == .push || day.intensity == .easy {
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
                        ForEach(workout.movements) { movement in
                            MovementRow(movement: movement, done: Binding(
                                get: { doneSets[movement.id] ?? 0 },
                                set: { value in
                                    if startedAt == nil { startedAt = Date() }
                                    doneSets[movement.id] = value
                                }))
                            RowDivider()
                        }
                        if let coolDown = StretchLibrary.routine(workout.coolDownID) {
                            NavigationLink { RoutineDetailView(routine: coolDown).toolbar(.hidden, for: .navigationBar) } label: {
                                TrainingRow(symbol: "figure.cooldown", title: "Stretch after", detail: "\(coolDown.title) · \(coolDown.lengthText)", done: false)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            let total = workout.movements.reduce(0) { $0 + $1.sets }
            let done = doneSets.values.reduce(0, +)
            Button {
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
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .accessibilityIdentifier("finishWorkout")
        }
    }
}

/// One exercise: name and dose; tap for how and why; tap the dots as you finish each set.
struct MovementRow: View {
    let movement: Movement
    @Binding var done: Int
    /// The set dots, only during a workout.
    var showsSets = true
    @State private var open = false

    init(movement: Movement, done: Binding<Int> = .constant(0), showsSets: Bool = true) {
        self.movement = movement
        _done = done
        self.showsSets = showsSets
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(spacing: 14) {
                    Image(systemName: movement.category.symbol)
                        .font(.system(size: 16))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(movement.name)
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text("\(movement.dose) · rest \(movement.restSeconds) s · \(movement.category.rawValue)")
                            .font(.umbraWide(13, .medium))
                            .foregroundStyle(Theme.mist)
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
                    info("HOW", movement.how)
                    info("WHY", movement.why)
                }
                .padding(.leading, 42)
                .transition(.opacity)
            }

            // One dot per set: tap the next one when a set is done, tap the last again to undo.
            if showsSets {
            HStack(spacing: 10) {
                ForEach(0..<movement.sets, id: \.self) { set in
                    Button {
                        withAnimation(.snappy) { done = set < done ? set : set + 1 }
                        if set >= done { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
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
            .padding(.leading, 42)
            }
        }
        .padding(.vertical, 14)
    }

    private func info(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.umbraWide(10))
                .tracking(1.4)
                .foregroundStyle(Theme.accent)
            Text(text)
                .font(.umbraWide(14, .medium))
                .foregroundStyle(Theme.paper)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Every athletic exercise, by category.
struct MovementLibraryView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "EXERCISES") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("Power first while you're fresh, then strength, then injury-proofing. Built for tennis and volleyball: jumping, landing, rotation and overhead hitting.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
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
