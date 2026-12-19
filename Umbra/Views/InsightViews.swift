import SwiftUI
import Charts
import UmbraKit

// MARK: - Morning brief / evening wrap

/// The note under the rings: two facts and one thing to do. Tap for the whole note.
struct BriefCard: View {
    let note: Insights.Note

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: note.kind == .morning ? "sun.max" : "moon.stars")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.accent)
                Text(note.title.uppercased()).umbraLabelStyle()
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.mist)
            }
            ForEach(note.lines.prefix(2), id: \.self) { line in
                Text(line)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.paper)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(note.tip)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Theme.accent)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .umbraCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("briefCard")
    }
}

struct BriefView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let note: Insights.Note
    let ask: (String) -> Void

    var body: some View {
        DetailPage(title: note.title.uppercased(), closeID: "closeBrief") {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(note.lines, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle().fill(Theme.accent).frame(width: 6, height: 6)
                        Text(line)
                            .font(.umbraWide(16, .medium))
                            .foregroundStyle(Theme.paper)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("TODAY").umbraLabelStyle()
                    Text(note.tip)
                        .font(.umbraWide(17, .semibold))
                        .foregroundStyle(Theme.paper)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 8)

                Button {
                    dismiss()
                    ask(note.kind == .morning ? "What should I focus on today?" : "How can I sleep better tonight?")
                } label: {
                    Label("Ask the Coach", systemImage: "sparkles")
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(Theme.paper)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .overlay(Capsule().stroke(Theme.accent, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .accessibilityIdentifier("askAboutBrief")
            }
        }
    }
}

// MARK: - Detail pages from the rings

enum MetricDetail: String, Identifiable {
    case sleep, recovery, strain, stress, trends
    var id: String { rawValue }
}

struct MetricDetailView: View {
    @Environment(AppModel.self) private var model
    let metric: MetricDetail

    var body: some View {
        let day = model.selectedDay
        let summary = model.summary(for: day)
        let history = model.history(before: day, days: 30)

        DetailPage(title: title, closeID: "closeDetail") {
            switch metric {
            case .sleep: SleepDetailContent(summary: summary, history: history)
            case .recovery: RecoveryDetailContent(summary: summary, history: history)
            case .strain: StrainDetailContent(summary: summary, history: history)
            case .stress: StressDetailContent(summary: summary)
            case .trends: TrendsContent(summary: summary, history: history)
            }
        }
    }

    private var title: String {
        switch metric {
        case .sleep: return "SLEEP"
        case .recovery: return "RECOVERY"
        case .strain: return "STRAIN"
        case .stress: return "STRESS"
        case .trends: return "TRENDS"
        }
    }
}

/// Full page with a blue X, a centred title and a scrolling body.
struct DetailPage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let closeID: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier(closeID)
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                content()
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

// MARK: Sleep

private struct SleepDetailContent: View {
    @Environment(AppModel.self) private var model
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        VStack(alignment: .leading, spacing: 28) {
            BigNumber(value: Format.percent(summary?.sleepPerformance), label: "SLEEP PERFORMANCE", color: Theme.moon)

            if let slept = summary?.sleepHours, let need = summary?.sleepNeedHours {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Slept \(Format.hoursMinutes(slept))")
                        Spacer()
                        Text("needed \(Format.hoursMinutes(need))").foregroundStyle(Theme.mist)
                    }
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                    ProgressBar(fraction: min(1, slept / max(need, 0.1)), color: Theme.moon)
                }
            }

            if let sleep = summary?.sleep {
                MetricGrid(items: [
                    ("In bed", clock(sleep.bedtime) + "–" + clock(sleep.wakeTime)),
                    ("Efficiency", "\(Int(sleep.efficiency))%"),
                    ("Fell asleep in", "\(sleep.latencyMinutes) min"),
                    ("Wake-ups", "\(sleep.disturbances)"),
                    ("Awake in bed", "\(sleep.awakeMinutes) min"),
                    ("Consistency", Insights.sleepConsistency(all, calendar: model.calendar).map { "\(Int($0))%" } ?? "—")
                ])
                if let light = sleep.lightMinutes, let deep = sleep.deepMinutes, let rem = sleep.remMinutes {
                    MetricGrid(items: [
                        ("Light", Insights.duration(Double(light) / 60)),
                        ("Deep", Insights.duration(Double(deep) / 60)),
                        ("REM", Insights.duration(Double(rem) / 60))
                    ])
                }
            }

            if let debt = Insights.sleepDebt(all) {
                InfoLine(title: "Sleep debt this week", value: debt < 0.1 ? "None" : Insights.duration(debt),
                         note: "Hours you slept less than you needed over the last 7 nights. Half of it is added to tonight's need.")
            }

            WeekChart(title: "HOURS OF SLEEP", days: all, color: Theme.moon) { $0.sleepHours }

            Text("Heart rate shows when you settled and woke up. Light, deep and REM are estimated from how fast and how steady your heart is and how far into the night you are, so treat them as a guide.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }

    private func clock(_ date: Date) -> String {
        Format.clock(date, timeZone: model.calendar.timeZone, uses24Hour: AppModel.uses24HourClock)
    }
}

// MARK: Recovery

private struct RecoveryDetailContent: View {
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        VStack(alignment: .leading, spacing: 28) {
            BigNumber(value: Format.percent(summary?.recovery), label: "RECOVERY", color: Theme.recovery(summary?.recoveryZone))

            VStack(alignment: .leading, spacing: 0) {
                Text("AGAINST YOUR 30-DAY NORMAL").umbraLabelStyle().padding(.bottom, 6)
                FactorRow(name: "HRV", unit: "ms", value: summary?.hrv, comparison: Insights.compare(summary?.hrv, with: history, \.hrv, days: 30), higherIsBetter: true)
                FactorRow(name: "Resting heart rate", unit: "bpm", value: summary?.restingHeartRate,
                          comparison: Insights.compare(summary?.restingHeartRate, with: history, \.restingHeartRate, days: 30), higherIsBetter: false)
                FactorRow(name: "Sleep performance", unit: "%", value: summary?.sleepPerformance,
                          comparison: Insights.compare(summary?.sleepPerformance, with: history, \.sleepPerformance, days: 30), higherIsBetter: true)
                FactorRow(name: "Breathing rate", unit: "rpm", value: summary?.respiratoryRate,
                          comparison: Insights.compare(summary?.respiratoryRate, with: history, \.respiratoryRate, days: 30), higherIsBetter: nil)
            }

            if let target = Insights.strainTarget(recovery: summary?.recovery) {
                InfoLine(title: "Strain target today", value: "\(Int(target.lowerBound))–\(Int(target.upperBound))",
                         note: "How hard to go today to keep improving without digging a hole.")
            }

            WeekChart(title: "RECOVERY", days: all, color: Theme.jade) { $0.recovery }
        }
    }
}

private struct FactorRow: View {
    let name: String
    let unit: String
    let value: Double?
    let comparison: Insights.Comparison?
    /// nil when neither direction is better.
    let higherIsBetter: Bool?

    var body: some View {
        HStack {
            Text(name)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer()
            if let comparison, abs(comparison.difference) >= 0.5 {
                let up = comparison.difference > 0
                let good = higherIsBetter.map { $0 == up }
                Image(systemName: up ? "arrow.up" : "arrow.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(good == nil ? Theme.mist : (good! ? Theme.jade : Theme.crimson))
            }
            Text(value.map { "\(Int($0.rounded())) \(unit)" } ?? "—")
                .font(.umbraNumber(16))
                .foregroundStyle(Theme.paper)
            if let comparison {
                Text("/ \(Int(comparison.average.rounded()))")
                    .font(.umbraNumber(14))
                    .foregroundStyle(Theme.mist)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
    }
}

// MARK: Strain

private struct StrainDetailContent: View {
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        VStack(alignment: .leading, spacing: 28) {
            BigNumber(value: Format.oneDecimal(summary?.dayStrain), label: "DAY STRAIN", color: Theme.indigo)

            if let target = Insights.strainTarget(recovery: summary?.recovery) {
                StrainTargetBar(strain: summary?.dayStrain ?? 0, target: target)
            }

            if let zones = summary?.zoneMinutes, zones.reduce(0, +) > 0 {
                VStack(alignment: .leading, spacing: 10) {
                    Text("HEART RATE ZONES").umbraLabelStyle()
                    let most = max(1, zones.max() ?? 1)
                    ForEach(Array(zones.enumerated()).reversed(), id: \.offset) { index, minutes in
                        HStack(spacing: 10) {
                            Text("Z\(index + 1)")
                                .font(.umbraNumber(14))
                                .foregroundStyle(Theme.mist)
                                .frame(width: 26, alignment: .leading)
                            GeometryReader { proxy in
                                Capsule().fill(Theme.indigo.opacity(0.35 + 0.13 * Double(index)))
                                    .frame(width: max(4, proxy.size.width * Double(minutes) / Double(most)))
                            }
                            .frame(height: 10)
                            Text(minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m")
                                .font(.umbraNumber(14))
                                .foregroundStyle(Theme.paper)
                                .frame(width: 60, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Zone \(index + 1), \(HeartZones.names[index]), \(minutes) minutes")
                    }
                }
            }

            MetricGrid(items: [
                ("Calories", summary?.calories.map { "\(Int($0)) kcal" } ?? "—"),
                ("Workouts", "\(summary?.activities.filter { !$0.kind.isRest }.count ?? 0)")
            ])

            WeekChart(title: "STRAIN", days: all, color: Theme.indigo) { $0.dayStrain }
        }
    }
}

private struct StrainTargetBar: View {
    let strain: Double
    let target: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TARGET \(Int(target.lowerBound))–\(Int(target.upperBound))").umbraLabelStyle()
                Spacer()
                Text(strain < target.lowerBound ? "Room for more" : strain > target.upperBound ? "Over target" : "On target")
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.paper)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    Capsule().fill(Theme.indigo.opacity(0.35))
                        .frame(width: width * (target.upperBound - target.lowerBound) / 21)
                        .offset(x: width * target.lowerBound / 21)
                    Circle().fill(Theme.paper)
                        .frame(width: 12, height: 12)
                        .offset(x: max(0, min(width - 12, width * strain / 21 - 6)))
                }
            }
            .frame(height: 12)
        }
    }
}

// MARK: Stress

private struct StressDetailContent: View {
    let summary: DaySummary?

    var body: some View {
        let points = summary?.stress ?? []
        VStack(alignment: .leading, spacing: 28) {
            BigNumber(value: Format.oneDecimal(summary?.averageStress), label: "AVERAGE STRESS (0–3)",
                      color: summary?.averageStress.map(Theme.stress) ?? Theme.mist)
            if points.isEmpty {
                Text("No stress readings for this day yet.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            } else {
                Chart(points) { point in
                    AreaMark(x: .value("Time", point.minuteOfDay), y: .value("Stress", point.value))
                        .foregroundStyle(Theme.accent.opacity(0.25))
                    LineMark(x: .value("Time", point.minuteOfDay), y: .value("Stress", point.value))
                        .foregroundStyle(Theme.accent)
                }
                .chartYScale(domain: 0...3)
                .chartPlotStyle { $0.clipped() }
                .chartXAxis {
                    AxisMarks(values: [360, 720, 1080, 1440]) { value in
                        AxisValueLabel { Text("\((value.as(Int.self) ?? 0) / 60):00").foregroundStyle(Theme.mist) }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: [0, 1, 2, 3]) { _ in AxisGridLine().foregroundStyle(Theme.hairline); AxisValueLabel() }
                }
                .frame(height: 200)

                let high = points.filter { $0.value >= 2 }.count * 15
                MetricGrid(items: [
                    ("High stress", high >= 60 ? "\(high / 60)h \(high % 60)m" : "\(high) min"),
                    ("Calmest", points.min { $0.value < $1.value }.map { "\($0.minuteOfDay / 60):\(String(format: "%02d", $0.minuteOfDay % 60))" } ?? "—")
                ])
            }
            Text("Stress compares your heart rate while you're not moving with the rest of your day. 0 is calm, 3 is high.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }
}

// MARK: Trends

private struct TrendsContent: View {
    let summary: DaySummary?
    let history: [DaySummary]
    @State private var range = 7

    var body: some View {
        let all = Array(([summary].compactMap { $0 } + history).prefix(range))
        VStack(alignment: .leading, spacing: 26) {
            Picker("Range", selection: $range) {
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("trendRange")

            WeekChart(title: "RECOVERY %", days: all, color: Theme.jade) { $0.recovery }
            WeekChart(title: "HRV (ms)", days: all, color: Theme.accent) { $0.hrv }
            WeekChart(title: "RESTING HEART RATE", days: all, color: Theme.crimson) { $0.restingHeartRate }
            WeekChart(title: "HOURS OF SLEEP", days: all, color: Theme.moon) { $0.sleepHours }
            WeekChart(title: "STRAIN", days: all, color: Theme.indigo) { $0.dayStrain }
        }
    }
}

// MARK: - Small parts

private struct BigNumber: View {
    let value: String
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 6) {
            Text(value)
                .font(.umbraNumber(54))
                .foregroundStyle(color)
            Text(label).umbraLabelStyle()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct MetricGrid: View {
    let items: [(String, String)]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
            ForEach(items, id: \.0) { item in
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.0.uppercased()).umbraLabelStyle()
                    Text(item.1)
                        .font(.umbraNumber(19))
                        .foregroundStyle(Theme.paper)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct InfoLine: View {
    let title: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title.uppercased()).umbraLabelStyle()
                Spacer()
                Text(value)
                    .font(.umbraNumber(18))
                    .foregroundStyle(Theme.paper)
            }
            Text(note)
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }
}

/// A small bar chart of one number over recent days, oldest on the left.
struct WeekChart: View {
    let title: String
    let days: [DaySummary]
    let color: Color
    let value: (DaySummary) -> Double?

    var body: some View {
        let points = days.compactMap { day in value(day).map { (day.day.startDate(in: .current), $0) } }.sorted { $0.0 < $1.0 }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).umbraLabelStyle()
                Spacer()
                if let average = Statistics.mean(points.map(\.1)) {
                    Text("avg \(average >= 30 ? "\(Int(average.rounded()))" : String(format: "%.1f", average))")
                        .font(.umbraNumber(13))
                        .foregroundStyle(Theme.mist)
                }
            }
            if points.count < 2 {
                Text("Not enough days yet.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
            } else {
                Chart(points, id: \.0) { point in
                    BarMark(x: .value("Day", point.0, unit: .day), y: .value(title, point.1))
                        .foregroundStyle(color.gradient)
                        .cornerRadius(3)
                }
                .chartXAxis(.hidden)
                .chartYAxis {
                    AxisMarks(position: .trailing) { _ in AxisGridLine().foregroundStyle(Theme.hairline); AxisValueLabel() }
                }
                .frame(height: 110)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
