import SwiftUI
import UmbraKit

/// Everything that isn't logging: guided gym workouts, and the few things you set up once.
struct GymAndPlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "GYM") { dismiss() }
                .overlay(alignment: .trailing) {
                    NavigationLink(value: TrainingView.Route.gymSetup) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .padding(.trailing, 12)
                    .accessibilityLabel("Plan and setup")
                    .accessibilityIdentifier("gymSetup")
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    if let trend = model.hrvTrend {
                        HRVTrendLine(trend: trend)
                    } else if let calibration = model.summary(for: model.today)?.calibration(Calibration.hrvTrendNights), !calibration.isDone {
                        Text("HRV trend is calibrating: \(calibration.text)")
                            .font(.umbraWide(13, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                    gym
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    // MARK: Gym

    private var gym: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("GUIDED GYM WORKOUTS")
            VStack(spacing: 0) {
                ForEach(TrainingLibrary.workouts) { workout in
                    NavigationLink(value: TrainingView.Route.workout(workout.id)) {
                        TrainingRow(symbol: workout.symbol, title: workout.title, detail: workout.subtitle, done: false)
                    }
                    .accessibilityIdentifier("workout-\(workout.id)")
                    if workout.id != TrainingLibrary.workouts.last?.id { RowDivider() }
                }
            }
            .buttonStyle(.plain)
        }
    }

}

/// Behind the icon on the Gym page: what you set once, and the list of exercises.
struct GymSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "PLAN AND SETUP") { dismiss() }
            ScrollView {
                rows
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: TrainingView.Route.week) {
                TrainingRow(symbol: "calendar", title: "Usual week",
                            detail: model.weekPlan.isEmpty ? "Optional: Umbra then plans each day around it" : tomorrow, done: false)
            }
            .accessibilityIdentifier("usualWeek")
            RowDivider()
            NavigationLink(value: TrainingView.Route.setup) {
                TrainingRow(symbol: "slider.horizontal.3", title: "Made for you", detail: "Gym time, focus, mobile joints and your steps", done: false)
            }
            .accessibilityIdentifier("trainingSetup")
            RowDivider()
            NavigationLink(value: TrainingView.Route.exercises) {
                TrainingRow(symbol: "dumbbell", title: "All exercises", detail: "\(TrainingLibrary.movements.count) moves with how and why", done: false)
            }
            .accessibilityIdentifier("exerciseLibrary")
            if model.settings.shoeGuideEnabled {
                RowDivider()
                NavigationLink(value: TrainingView.Route.shoes) {
                    TrainingRow(symbol: "shoe", title: "Shoes", detail: "What to look for with your feet", done: false)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var tomorrow: String {
        let sessions = model.weekPlan.sessions(on: model.todayWeekday % 7 + 1)
        return "Tomorrow: " + (sessions.isEmpty ? "nothing planned" : sessions.map(\.title).joined(separator: " + "))
    }
}

/// One quiet line: how this week's HRV compares with your normal.
struct HRVTrendLine: View {
    let trend: HRVReadiness.Trend

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: trend == .above ? "arrow.up.right" : trend == .below ? "arrow.down.right" : "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(trend == .below ? Theme.amber : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.title)
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.paper)
                Text(trend.advice)
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hrvTrend")
    }
}
