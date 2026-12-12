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

/// "My day": activities, auto-detected or logged.
struct ActivitiesCard: View {
    let activities: [ActivitySummary]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("MY DAY").umbraLabelStyle()
            if activities.isEmpty {
                Text("No activities yet")
                    .font(.subheadline)
                    .foregroundStyle(Theme.mist)
            } else {
                ForEach(activities) { activity in
                    ActivityRow(activity: activity)
                    if activity.id != activities.last?.id {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
        }
        .umbraCard()
    }
}

private struct ActivityRow: View {
    let activity: ActivitySummary

    private var icon: String {
        switch activity.kind {
        case .tennis: return "figure.tennis"
        case .weightlifting: return "dumbbell"
        case .running: return "figure.run"
        case .walking: return "figure.walk"
        case .cycling: return "figure.outdoor.cycle"
        case .activity: return "waveform.path.ecg"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(Theme.paper)
                .frame(width: 36, height: 36)
                .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(activity.kind.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.paper)
                    if activity.wasAutoDetected {
                        Text("AUTO")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(Theme.mist)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
                    }
                }
                Text("\(activity.start.formatted(date: .omitted, time: .shortened)) · \(activity.durationMinutes) min · \(activity.averageHeartRate) bpm avg")
                    .font(.caption)
                    .foregroundStyle(Theme.mist)
            }
            Spacer()
            Text(Format.oneDecimal(activity.strain))
                .font(.umbraNumber(18))
                .foregroundStyle(Theme.indigo)
        }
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
                .chartXScale(domain: time(minute: 6 * 60)...time(minute: 24 * 60))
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
