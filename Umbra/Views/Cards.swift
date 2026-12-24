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
        case .biking: return "bicycle"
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

/// Stress 0–3 across the day, like WHOOP's Stress Monitor: when it last updated and the level now on top,
/// sleep and naps as shaded bands with a moon (or bed) above them, and a dashed line at "now".
struct StressCard: View {
    let points: [StressPoint]
    let bands: [StressBands.Band]
    let day: DayKey
    let calendar: Calendar
    /// Minute of the day it is now, for today; nil for past days (the chart runs to midnight).
    let nowMinute: Int?
    let uses24Hour: Bool
    /// The first days can only be compared with themselves: then it shows how many nights are in.
    let calibration: Calibration?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("STRESS MONITOR").umbraLabelStyle()
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.mist)
            }

            HStack(alignment: .firstTextBaseline) {
                if let calibration, !calibration.isDone {
                    Text("Calibrating: \(calibration.text)")
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                } else if let latest = points.last {
                    Text("Last updated \(clock(latest.minuteOfDay))")
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                    Spacer()
                    Text(StressMonitor.level(for: latest.value).rawValue.uppercased())
                        .font(.umbraWide(13, .bold))
                        .tracking(1.4)
                        .foregroundStyle(Theme.stress(latest.value))
                    Text(Format.oneDecimal(latest.value))
                        .font(.umbraNumber(22))
                        .foregroundStyle(Theme.paper)
                } else {
                    Text("No stress data yet")
                        .font(.subheadline)
                        .foregroundStyle(Theme.mist)
                }
            }

            if !points.isEmpty {
                chart
            }
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stressCard")
    }

    private var chart: some View {
        Chart {
            ForEach(Array(bands.enumerated()), id: \.offset) { _, band in
                // The shaded rest period, full height…
                RectangleMark(xStart: .value("From", time(band.startMinute)), xEnd: .value("To", time(band.endMinute)),
                              yStart: .value("Low", 0), yEnd: .value("High", 3))
                    .foregroundStyle(Theme.moon.opacity(0.10))
                // …and a solid bar along the top.
                RectangleMark(xStart: .value("From", time(band.startMinute)), xEnd: .value("To", time(band.endMinute)),
                              yStart: .value("Low", 2.94), yEnd: .value("High", 3))
                    .foregroundStyle(Theme.moon.opacity(0.8))
            }

            ForEach(points) { point in
                AreaMark(x: .value("Time", time(point.minuteOfDay)), y: .value("Stress", point.value))
                    .foregroundStyle(
                        LinearGradient(colors: [Theme.indigo.opacity(0.35), Theme.indigo.opacity(0.02)], startPoint: .top, endPoint: .bottom)
                    )
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Time", time(point.minuteOfDay)), y: .value("Stress", point.value))
                    .foregroundStyle(Theme.paper)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
            }

            if let nowMinute {
                RuleMark(x: .value("Now", time(nowMinute)))
                    .foregroundStyle(Theme.paper.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartYScale(domain: 0...3)
        .chartXScale(domain: time(startMinute)...time(endMinute))
        // Keep the curve inside the card, even where the smoothing overshoots.
        .chartPlotStyle { $0.clipped() }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 1, 2, 3]) { value in
                AxisGridLine().foregroundStyle(Theme.hairline)
                AxisValueLabel { Text("\(value.as(Int.self) ?? 0)").foregroundStyle(Theme.mist) }
            }
        }
        .chartXAxis {
            AxisMarks(values: xLabels.map(time)) { value in
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(Format.clock(date, timeZone: calendar.timeZone, uses24Hour: uses24Hour))
                            .foregroundStyle(Theme.mist)
                    }
                }
            }
        }
        // Moon over sleep, bed over naps, sitting just above the bars.
        .chartOverlay { proxy in
            GeometryReader { geometry in
                if let anchor = proxy.plotFrame {
                    let plot = geometry[anchor]
                    ForEach(Array(bands.enumerated()), id: \.offset) { _, band in
                        if let x = proxy.position(forX: time((band.startMinute + band.endMinute) / 2)) {
                            Image(systemName: band.isNap ? "bed.double.fill" : "moon.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.paper)
                                .position(x: plot.minX + x, y: plot.minY - 13)
                        }
                    }
                }
            }
        }
        .padding(.top, 24)
        .frame(height: 170)
    }

    /// 06:00, or earlier when the day's first reading or rest started earlier (after a late night).
    private var startMinute: Int {
        let first = (points.map(\.minuteOfDay) + bands.map(\.startMinute)).min() ?? 6 * 60
        return min(6 * 60, max(0, first / 60 * 60))
    }

    private var endMinute: Int {
        guard let nowMinute else { return 24 * 60 }
        return min(24 * 60, max(nowMinute, (points.last?.minuteOfDay ?? 0)) + 10)
    }

    /// The start, two hours in between and the end (or now).
    private var xLabels: [Int] {
        let end = nowMinute ?? 24 * 60
        let span = end - startMinute
        guard span > 3 * 60 else { return [startMinute, end] }
        let a = (startMinute + span / 3) / 60 * 60
        let b = (startMinute + 2 * span / 3) / 60 * 60
        return [startMinute, a, b, end]
    }

    private func time(_ minute: Int) -> Date {
        day.startDate(in: calendar).addingTimeInterval(Double(minute) * 60)
    }

    private func clock(_ minute: Int) -> String {
        Format.clock(time(minute), timeZone: calendar.timeZone, uses24Hour: uses24Hour)
    }
}
