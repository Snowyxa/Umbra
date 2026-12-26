import SwiftUI
import UmbraKit

/// One week of the logbook: the total, seven bars if you want them, and every workout. Tap one to change it.
struct WeekBlock: View {
    let weeksAgo: Int
    var showsBars = false
    let open: (ActivitySummary) -> Void
    @Environment(AppModel.self) private var model

    private static let barHeight: CGFloat = 64

    var body: some View {
        let week = model.trainedWeek(weeksAgo: weeksAgo)
        // An earlier week without workouts isn't worth a line.
        if weeksAgo == 0 || !week.workouts.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                // On the Workouts page the week itself opens the logbook with the weeks before it.
                if showsBars {
                    NavigationLink(value: TrainingView.Route.logbook) {
                        VStack(spacing: 20) {
                            header(week)
                            bars(week)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens your logbook")
                    .accessibilityIdentifier("logbook")
                } else {
                    header(week)
                }
                VStack(spacing: 0) {
                    ForEach(week.workouts) { workout in
                        Button { open(workout) } label: {
                            TrainingRow(symbol: workout.kind.symbol, title: workout.kind.logTitle, detail: detail(workout), done: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("logged-\(workout.kind.rawValue)")
                        if workout.id != week.workouts.last?.id { RowDivider() }
                    }
                }
            }
        }
    }

    private func header(_ week: TrainedWeek) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(TrainedWeek.title(weeksAgo: weeksAgo, monday: model.monday(weeksAgo: weeksAgo), calendar: model.calendar))
                .font(.umbraWide(17, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer()
            Text(week.text)
                .font(.umbraWide(13, .medium))
                .foregroundStyle(Theme.mist)
            if showsBars {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.mist.opacity(0.6))
            }
        }
    }

    /// One bar per day: the longer you trained, the higher.
    private func bars(_ week: TrainedWeek) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(1...7, id: \.self) { weekday in
                let minutes = week.minutes(on: weekday)
                let isToday = weekday == model.todayWeekday
                VStack(spacing: 10) {
                    Capsule()
                        .fill(minutes > 0 ? Theme.accent : Theme.hairline)
                        .frame(width: 8, height: height(minutes, in: week))
                    Text(String(WeekPlan.name(weekday).prefix(1)))
                        .font(.umbraWide(12, isToday ? .bold : .medium))
                        .foregroundStyle(isToday ? Theme.paper : Theme.mist)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(WeekPlan.name(weekday)): \(minutes > 0 ? TrainedWeek.length(minutes) : "no workouts")")
            }
        }
        .frame(height: Self.barHeight + 28, alignment: .bottom)
        .animation(.snappy, value: week)
    }

    /// A dot for a day without training. Two hours fills the bar, unless you trained longer than that.
    private func height(_ minutes: Int, in week: TrainedWeek) -> CGFloat {
        guard minutes > 0 else { return 8 }
        let longest = max(120, (1...7).map { week.minutes(on: $0) }.max() ?? 0)
        return max(14, Self.barHeight * CGFloat(minutes) / CGFloat(longest))
    }

    private func detail(_ workout: ActivitySummary) -> String {
        let day = WeekPlan.name(WeekPlan.weekday(of: workout.start, calendar: model.calendar))
        var parts = [day, TrainedWeek.length(workout.durationMinutes)]
        if let focus = workout.focus, !focus.isEmpty { parts.insert(GymFocus.list(focus), at: 1) }
        if model.isProcessing(workout) { parts.append("processing") } else if workout.averageHeartRate > 0 { parts.append("strain \(Format.oneDecimal(workout.strain))") }
        return parts.joined(separator: " · ")
    }
}

/// The last twelve weeks, newest first.
struct LogbookView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "LOGBOOK") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    ForEach(0..<12, id: \.self) { ago in
                        WeekBlock(weeksAgo: ago) { editing = .existing($0) }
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

extension ActivitySummary.Kind {
    /// The short names people use in a logbook.
    var logTitle: String {
        switch self {
        case .weightlifting: return "Gym"
        case .activity: return "Something else"
        default: return title
        }
    }
}
