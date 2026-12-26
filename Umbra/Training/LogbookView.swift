import SwiftUI
import UmbraKit

/// One week of the logbook: the total, seven bars if you want them, and one short line per day you trained. Tap a day to see it.
struct WeekBlock: View {
    let weeksAgo: Int
    var showsBars = false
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
                    ForEach(week.trainedDays) { day in
                        NavigationLink(value: TrainingView.Route.day(model.monday(weeksAgo: weeksAgo).adding(days: day.weekday - 1, calendar: model.calendar))) {
                            row(day, minutes: week.minutes(on: day.weekday))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("trainedDay-\(day.weekday)")
                        if day.id != week.trainedDays.last?.id { RowDivider() }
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

    /// The day, pictures of what you did, and how long. The rest is on the day's own page.
    private func row(_ day: TrainedWeek.Day, minutes: Int) -> some View {
        HStack(spacing: 14) {
            Text(WeekPlan.name(day.weekday))
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer(minLength: 8)
            ForEach(day.kinds, id: \.self) { kind in
                Image(systemName: kind.symbol)
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.accent)
            }
            Text(day.workouts.contains(where: { model.isProcessing($0) }) ? "processing" : TrainedWeek.length(minutes))
                .font(.umbraWide(13, .medium))
                .foregroundStyle(Theme.mist)
                .frame(minWidth: 84, alignment: .trailing)
            Chevron()
        }
        .lineLimit(1)
        .padding(.vertical, 16)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(WeekPlan.name(day.weekday)): \(day.kinds.map(\.logTitle).joined(separator: ", ")), \(TrainedWeek.length(minutes))")
    }
}

/// The last twelve weeks, newest first.
struct LogbookView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            BackBar(title: "LOGBOOK") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    ForEach(0..<12, id: \.self) { ago in
                        WeekBlock(weeksAgo: ago)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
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
