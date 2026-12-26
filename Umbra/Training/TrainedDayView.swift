import SwiftUI
import UmbraKit

/// One day you trained: every workout with its numbers, its exercises and what it did.
struct TrainedDayView: View {
    let day: DayKey
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        let workouts = model.workouts(on: day)
        let gym = workouts.first { $0.kind.isLifting }
        VStack(spacing: 0) {
            BackBar(title: WeekPlan.name(WeekPlan.weekday(of: day.startDate(in: model.calendar), calendar: model.calendar)).uppercased()) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    ForEach(workouts) { workout in
                        // Sets are saved per day, so they go with the first gym session.
                        TrainedWorkout(workout: workout, lifts: workout.id == gym?.id ? model.strengthLog.lifts(on: day) : []) {
                            editing = .existing(workout)
                        }
                        // Changing its times gives it new numbers, so it's worked out again.
                        .id("\(workout.id)-\(workout.start)-\(workout.end)-\(workout.strain)")
                    }
                    if workouts.isEmpty {
                        Text("No workouts on this day anymore.")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .fullScreenCover(item: $editing) { target in
            ActivityEditorView(target: target) { editing = nil }
        }
    }
}

private struct TrainedWorkout: View {
    let workout: ActivitySummary
    let lifts: [StrengthLog.Entry]
    let edit: () -> Void
    @Environment(AppModel.self) private var model
    /// Worked out once: it reads a month of days.
    @State private var review: LookBack.Review?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: workout.kind.symbol)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.kind.logTitle)
                        .font(.umbraWide(20, .semibold))
                        .foregroundStyle(Theme.paper)
                    Text("\(model.timeRange(workout.start, workout.end)) · \(TrainedWeek.length(workout.durationMinutes))")
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                }
                Spacer(minLength: 8)
                Button("Edit", action: edit)
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("editWorkout")
            }

            if let focus = workout.focus, !focus.isEmpty {
                Text(GymFocus.list(focus))
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.paper)
                    .accessibilityIdentifier("trainedFocus")
            }

            if model.isProcessing(workout) {
                Text("Processing. The numbers come when the band has sent everything.")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
            } else if workout.averageHeartRate > 0 {
                VStack(spacing: 0) {
                    StatLine(title: "Strain", value: Format.oneDecimal(workout.strain))
                    StatLine(title: "Average heart rate", value: "\(workout.averageHeartRate) bpm")
                    StatLine(title: "Active calories", value: "\(Int(workout.calories)) kcal")
                }
            }

            if !lifts.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(lifts, id: \.liftID) { entry in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(LiftLibrary.lift(entry.liftID)?.name ?? entry.liftID)
                                .font(.umbraWide(14, .semibold))
                                .foregroundStyle(Theme.paper)
                            Text(entry.sets.map(\.text).joined(separator: "  ·  "))
                                .font(.umbraWide(13, .medium))
                                .foregroundStyle(Theme.mist)
                        }
                    }
                }
            }

            if let review {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(review.lines, id: \.self) { Text($0).foregroundStyle(Theme.mist) }
                }
                .font(.umbraWide(13, .medium))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { if review == nil, !model.isProcessing(workout) { review = model.review(of: workout) } }
    }
}
