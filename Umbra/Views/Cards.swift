import Charts
import SwiftUI
import UmbraKit

/// "Tonight's sleep": sundown and recommended bedtime on the left, alarm on the right.
struct SleepCardView: View {
    let card: SleepCardState
    let goal: SleepGoal
    let onEditAlarm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("TONIGHT'S SLEEP").umbraLabelStyle()
                Spacer()
                Text(goal.title.uppercased())
                    .font(.umbraLabel)
                    .tracking(1.4)
                    .foregroundStyle(Theme.moon)
            }

            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    TimeRow(icon: "sun.horizon", label: "Sundown", time: card.sundown)
                    TimeRow(icon: "moon.stars", label: "Bedtime", time: card.bedtime)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle()
                    .fill(Theme.hairline)
                    .frame(width: 0.5)
                    .padding(.vertical, 2)

                Button(action: onEditAlarm) {
                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: card.alarmIsOn ? "alarm" : "alarm.waves.left.and.right")
                                .font(.system(size: 12))
                            Text(card.alarmMode.uppercased())
                                .font(.umbraLabel)
                                .tracking(1.4)
                        }
                        .foregroundStyle(Theme.mist)
                        Text(card.alarmTime)
                            .font(.umbraNumber(34))
                            .foregroundStyle(card.alarmIsOn ? Theme.paper : Theme.mist)
                        Text("Tap to edit")
                            .font(.caption2)
                            .foregroundStyle(Theme.mist.opacity(0.8))
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Alarm \(card.alarmTime). Edit")
                .accessibilityIdentifier("alarmButton")
            }
        }
        .umbraCard()
    }
}

private struct TimeRow: View {
    let icon: String
    let label: String
    let time: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundStyle(Theme.moon)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.caption).foregroundStyle(Theme.mist)
                Text(time).font(.umbraNumber(20)).foregroundStyle(Theme.paper)
            }
        }
    }
}

/// Last night's sleep in one line, plus the key night numbers.
struct SleepSummaryCard: View {
    let line: String
    let summary: DaySummary?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bed.double")
                .font(.system(size: 18))
                .foregroundStyle(Theme.moon)
            VStack(alignment: .leading, spacing: 2) {
                Text("SLEEP").umbraLabelStyle()
                Text(line)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.paper)
            }
            Spacer()
            if let performance = summary?.sleepPerformance {
                Text(Format.percent(performance))
                    .font(.umbraNumber(20))
                    .foregroundStyle(Theme.moon)
            }
        }
        .umbraCard()
    }
}

/// "My day", like WHOOP's Today's Activities: each activity with a duration pill and its times,
/// and a button to add one. Tap an activity to edit or delete it.
struct ActivitiesCard: View {
    let activities: [ActivitySummary]
    let onAdd: () -> Void
    let onSelect: (ActivitySummary) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MY DAY").umbraLabelStyle()
            if activities.isEmpty {
                Text("Nothing yet. Sleep and workouts show up here by themselves.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mist)
            } else {
                ForEach(activities) { activity in
                    Button { onSelect(activity) } label: {
                        ActivityRow(activity: activity, start: model.clock(activity.start), end: model.clock(activity.end))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("activity-\(activity.kind.rawValue)")
                }
            }
            Button(action: onAdd) {
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                    Text("ADD ACTIVITY")
                        .font(.umbraWide(13))
                        .tracking(1.4)
                }
                .foregroundStyle(Theme.paper)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("addActivityButton")
        }
        .umbraCard()
    }
}

/// Icon and colour for each kind of activity.
enum ActivityLook {
    static func icon(_ kind: ActivitySummary.Kind) -> String {
        switch kind {
        case .sleep: return "moon.fill"
        case .nap: return "powersleep"
        case .tennis, .padel: return "figure.tennis"
        case .weightlifting: return "dumbbell.fill"
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .cycling: return "figure.outdoor.cycle"
        case .swimming: return "figure.pool.swim"
        case .hiking: return "figure.hiking"
        case .football: return "figure.soccer"
        case .basketball: return "figure.basketball"
        case .volleyball: return "figure.volleyball"
        case .yoga: return "figure.yoga"
        case .stretching: return "figure.flexibility"
        case .activity: return "figure.mixed.cardio"
        }
    }

    static func color(_ kind: ActivitySummary.Kind) -> Color {
        kind.isRest ? Theme.moon : Theme.accent
    }

    /// "8:26" for a duration.
    static func duration(_ activity: ActivitySummary) -> String {
        let minutes = activity.durationMinutes
        return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }
}

private struct ActivityRow: View {
    let activity: ActivitySummary
    let start: String
    let end: String

    var body: some View {
        HStack(spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: ActivityLook.icon(activity.kind))
                    .font(.system(size: 15, weight: .semibold))
                Text(ActivityLook.duration(activity))
                    .font(.umbraNumber(18))
            }
            .foregroundStyle(Theme.ink)
            .frame(width: 96, height: 44)
            .background(ActivityLook.color(activity.kind), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(activity.kind.title.uppercased())
                    .font(.umbraWide(13))
                    .tracking(1.2)
                    .foregroundStyle(Theme.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 6) {
                    if !activity.kind.isRest, activity.strain > 0 {
                        Text("Strain \(Format.oneDecimal(activity.strain))")
                    }
                    if activity.wasAutoDetected {
                        Text("AUTO")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
                            .fixedSize()
                    }
                }
                .lineLimit(1)
                .font(.caption)
                .foregroundStyle(Theme.mist)
            }
            Spacer(minLength: 4)
            // Start over end, like WHOOP.
            VStack(alignment: .trailing, spacing: 4) {
                Text(start)
                Text(end)
            }
            .font(.umbraNumber(14))
            .foregroundStyle(Theme.mist)
            .fixedSize()
        }
        .padding(10)
        .background(Theme.cardRaised.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// Stress 0–3 across the day.
struct StressCard: View {
    let points: [StressPoint]
    let day: DayKey
    let calendar: Calendar

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("STRESS MONITOR").umbraLabelStyle()
                Spacer()
                if let latest = points.last {
                    Text(Format.oneDecimal(latest.value))
                        .font(.umbraNumber(20))
                        .foregroundStyle(Theme.stress(latest.value))
                    Text(StressMonitor.level(for: latest.value).rawValue.uppercased())
                        .umbraLabelStyle()
                }
            }

            if points.isEmpty {
                Text("No stress data yet")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mist)
            } else {
                Chart(points) { point in
                    AreaMark(
                        x: .value("Time", time(of: point)),
                        y: .value("Stress", point.value)
                    )
                    .foregroundStyle(
                        LinearGradient(colors: [Theme.indigo.opacity(0.35), Theme.indigo.opacity(0.02)], startPoint: .top, endPoint: .bottom)
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Time", time(of: point)),
                        y: .value("Stress", point.value)
                    )
                    .foregroundStyle(Theme.paper)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.catmullRom)
                }
                .chartYScale(domain: 0...3)
                .chartXScale(domain: time(minute: startMinute)...time(minute: 24 * 60))
                // Keep the curve inside the card, even where the smoothing overshoots.
                .chartPlotStyle { $0.clipped() }
                .chartYAxis {
                    AxisMarks(values: [0, 1, 2, 3]) { _ in
                        AxisGridLine().foregroundStyle(Theme.hairline)
                        AxisValueLabel().foregroundStyle(Theme.mist)
                    }
                }
                .chartXAxis {
                    AxisMarks(values: [time(minute: 9 * 60), time(minute: 15 * 60), time(minute: 21 * 60)]) { _ in
                        AxisValueLabel(format: .dateTime.hour()).foregroundStyle(Theme.mist)
                    }
                }
                .frame(height: 130)
            }
        }
        .umbraCard()
    }

    /// 06:00, or the hour of the first reading when the day started earlier (after a late night).
    private var startMinute: Int {
        let first = points.map(\.minuteOfDay).min() ?? 6 * 60
        return min(6 * 60, max(0, first / 60 * 60))
    }

    private func time(of point: StressPoint) -> Date {
        time(minute: point.minuteOfDay)
    }

    private func time(minute: Int) -> Date {
        day.startDate(in: calendar).addingTimeInterval(Double(minute) * 60)
    }
}

/// Health numbers in a 3 × 2 grid.
struct StatsGrid: View {
    let stats: [DashboardState.Stat]

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("HEALTH").umbraLabelStyle()
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(stats) { stat in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stat.title)
                            .font(.caption)
                            .foregroundStyle(Theme.mist)
                            .lineLimit(1)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(stat.value)
                                .font(.umbraNumber(20))
                                .foregroundStyle(Theme.paper)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if !stat.unit.isEmpty {
                                Text(stat.unit)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.mist)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .umbraCard()
    }
}
