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

/// WHOOP's sleep page, made calmer: the performance ring, hours against need, the night as a
/// stage graph, then Awake / Light / SWS (Deep) / REM with time and share of the night.
private struct SleepDetailContent: View {
    @Environment(AppModel.self) private var model
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        VStack(alignment: .leading, spacing: 30) {
            BigRing(fraction: (summary?.sleepPerformance ?? 0) / 100, value: Format.percent(summary?.sleepPerformance),
                    label: "SLEEP\nPERFORMANCE", color: Theme.moon)

            StatPanel(legend: nil) {
                ContributorRow(symbol: "moon.zzz", title: "Hours vs. needed",
                               percent: summary.flatMap { s in s.sleepHours.flatMap { h in s.sleepNeedHours.map { min(100, h / max($0, 0.1) * 100) } } })
                ContributorRow(symbol: "calendar", title: "Sleep consistency",
                               percent: Insights.sleepConsistency(all, calendar: model.calendar))
                ContributorRow(symbol: "bed.double", title: "Sleep efficiency", percent: summary?.sleep?.efficiency)
                ContributorRow(symbol: "waveform.path.ecg", title: "Restorative sleep",
                               percent: summary?.sleep.flatMap { sleep in
                                   SleepStageBreakdown.restorativeMinutes(sleep).map { Double($0) / Double(max(1, sleep.asleepMinutes)) * 100 / 0.45 }
                               }.map { min(100, $0) })
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Last Night's Sleep").font(.umbraWide(22, .bold)).foregroundStyle(Theme.paper)
                Text("Today vs. prior 30 days").font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
            }

            if let slept = summary?.sleepHours {
                let average = Statistics.mean(history.prefix(30).compactMap(\.sleepHours))
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HOURS OF SLEEP").umbraLabelStyle()
                        HStack(spacing: 8) {
                            Text(Format.hoursMinutes(slept)).font(.umbraNumber(34)).foregroundStyle(Theme.paper)
                            if let average {
                                TrendArrow(trend: slept > average ? .up : .down, isGood: slept > average)
                            }
                        }
                        if let average {
                            Text(Format.hoursMinutes(average)).font(.umbraNumber(15)).foregroundStyle(Theme.mist)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("NEEDED").umbraLabelStyle()
                        Text(Format.hoursMinutes(summary?.sleepNeedHours)).font(.umbraNumber(20)).foregroundStyle(Theme.paper)
                    }
                }
            }

            if let sleep = summary?.sleep {
                if let graph = sleep.hypnogram, !graph.isEmpty {
                    Hypnogram(blocks: graph, bedtime: sleep.bedtime, wakeTime: sleep.wakeTime, clock: clock)
                }

                if let rows = SleepStageBreakdown.make(sleep) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            RoundedRectangle(cornerRadius: 2).stroke(Theme.mist, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                                .frame(width: 12, height: 12)
                            Text("TYPICAL RANGE").umbraLabelStyle()
                            Spacer()
                            Text("DURATION").umbraLabelStyle()
                            Text(Format.hoursMinutes(Double(sleep.inBedMinutes) / 60)).font(.umbraNumber(18)).foregroundStyle(Theme.paper)
                        }
                        .padding(.bottom, 4)
                        ForEach(rows) { row in
                            ShareRow(row: row, color: SleepColors.color(forTitle: row.title), typical: typicalRange(row.title))
                        }
                    }
                    .accessibilityIdentifier("sleepStages")
                } else {
                    Text("Stages show after a night of at least two hours with most of it recorded.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                }

                MetricGrid(items: [
                    ("In bed", clock(sleep.bedtime) + "–" + clock(sleep.wakeTime)),
                    ("Efficiency", "\(Int(sleep.efficiency))%"),
                    ("Fell asleep in", "\(sleep.latencyMinutes) min"),
                    ("Wake-ups", "\(sleep.disturbances)"),
                    ("Time in bed", Format.hoursMinutes(Double(sleep.inBedMinutes) / 60)),
                    ("Consistency", Insights.sleepConsistency(all, calendar: model.calendar).map { "\(Int($0))%" } ?? "—")
                ])
            }

            if let debt = Insights.sleepDebt(all) {
                InfoLine(title: "Sleep debt this week", value: debt < 0.1 ? "None" : Insights.duration(debt),
                         note: "Hours you slept less than you needed over the last 7 nights. Half of it is added to tonight's need.")
            }

            WeekChart(title: "HOURS OF SLEEP", days: all, color: Theme.moon) { $0.sleepHours }

            Text("Heart rate and wrist motion show when you settled and woke up. Light, SWS (deep) and REM are estimated from how fast and how steady your heart is and how far into the night you are (Walch 2019, Altini 2021), so treat them as a guide, not a sleep lab.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }

    private func clock(_ date: Date) -> String {
        Format.clock(date, timeZone: model.calendar.timeZone, uses24Hour: AppModel.uses24HourClock)
    }

    /// Your usual share of the night for a stage: the middle half of your last 30 nights.
    private func typicalRange(_ title: String) -> ClosedRange<Double>? {
        let shares = history.prefix(30).compactMap { $0.sleep.flatMap(SleepStageBreakdown.make) }
            .compactMap { rows in rows.first { $0.title == title }.map { Double($0.percent) } }
        guard shares.count >= 4, let low = Statistics.percentile(shares, 0.25),
              let high = Statistics.percentile(shares, 0.75) else { return nil }
        return low...max(high, low + 1)
    }
}

/// Stage colours: awake bright, then light, REM and deep from light to deep blue.
enum SleepColors {
    static let awake = Color(hex: 0xD9DDE2)
    static let light = Color(hex: 0xB3A6F5)
    static let rem = Color(hex: 0xA35BE8)
    static let deep = Color(hex: 0xEE8FE0)

    static func color(_ stage: SleepStages.Stage) -> Color {
        switch stage {
        case .awake: return awake
        case .light: return light
        case .rem: return rem
        case .deep: return deep
        }
    }

    static func color(forTitle title: String) -> Color {
        switch title {
        case "Awake": return awake
        case "Light": return light
        case "REM": return rem
        default: return deep
        }
    }
}

/// The night as blocks on four lanes (Awake on top, SWS at the bottom), bedtime to wake time.
private struct Hypnogram: View {
    let blocks: [SleepSegment]
    let bedtime: Date
    let wakeTime: Date
    let clock: (Date) -> String

    /// Bottom to top (a chart's y grows upwards): SWS at the bottom, Awake on top.
    private static let lanes: [SleepStages.Stage] = [.deep, .light, .rem, .awake]
    private static func laneName(_ stage: SleepStages.Stage) -> String {
        switch stage {
        case .awake: return "Awake"
        case .rem: return "REM"
        case .light: return "Light"
        case .deep: return "SWS"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAST NIGHT").umbraLabelStyle()
            Chart {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    let lane = Self.lanes.firstIndex(of: block.stage) ?? 0
                    RectangleMark(
                        xStart: .value("From", block.startMinute),
                        xEnd: .value("To", block.startMinute + block.minutes),
                        yStart: .value("Top", Double(lane) + 0.12),
                        yEnd: .value("Bottom", Double(lane) + 0.88)
                    )
                    .foregroundStyle(SleepColors.color(block.stage))
                    .cornerRadius(2)
                }
            }
            .chartYScale(domain: 0...4)
            .chartXScale(domain: 0...max(1, blocks.last.map { $0.startMinute + $0.minutes } ?? 1))
            .chartYAxis {
                AxisMarks(position: .leading, values: [0.5, 1.5, 2.5, 3.5]) { value in
                    AxisValueLabel {
                        let index = Int(value.as(Double.self) ?? 0)
                        Text(Self.laneName(Self.lanes[min(3, max(0, index))]))
                            .font(.umbraWide(10, .semibold))
                            .foregroundStyle(Theme.mist)
                    }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 150)
            HStack {
                Text(clock(bedtime))
                Spacer()
                Text(clock(wakeTime))
            }
            .font(.umbraNumber(12))
            .foregroundStyle(Theme.mist)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep stages from \(clock(bedtime)) to \(clock(wakeTime))")
        .accessibilityIdentifier("hypnogram")
    }
}

/// One line of a time table, WHOOP style: circle, name and coloured percent, time on the right,
/// and below a bar for the share with your typical range as a dashed box.
private struct ShareRow: View {
    let row: TimeShare
    let color: Color
    var typical: ClosedRange<Double>?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle().stroke(Theme.paper, lineWidth: 1.5).frame(width: 22, height: 22)
                Text(row.title.uppercased()).font(.umbraWide(13, .bold)).tracking(1.2).foregroundStyle(Theme.paper)
                Text("\(row.percent)%").font(.umbraNumber(15)).foregroundStyle(color)
                Spacer()
                Text(Format.hoursMinutes(Double(row.minutes) / 60)).font(.umbraNumber(20)).foregroundStyle(Theme.paper)
            }
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3).fill(Theme.hairline.opacity(0.8))
                    RoundedRectangle(cornerRadius: 3).fill(color)
                        .frame(width: max(row.minutes > 0 ? 6 : 0, width * Double(row.percent) / 100))
                    if let typical {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(Theme.paper.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                            .background(Theme.paper.opacity(0.08))
                            .frame(width: max(6, width * (typical.upperBound - typical.lowerBound) / 100))
                            .offset(x: width * typical.lowerBound / 100)
                    }
                }
            }
            .frame(height: 18)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title), \(Format.hoursMinutes(Double(row.minutes) / 60)), \(row.percent) percent")
    }
}

/// A small fact under the big ring.
private struct HeadlineFact: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.umbraNumber(20))
                .foregroundStyle(Theme.paper)
            Text(title).umbraLabelStyle().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Recovery

private struct RecoveryDetailContent: View {
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        let zone = summary?.recoveryZone
        VStack(alignment: .leading, spacing: 30) {
            BigRing(fraction: (summary?.recovery ?? 0) / 100, value: Format.percent(summary?.recovery),
                    label: "RECOVERY", color: Theme.recovery(zone))

            if let note = DashboardState.make(from: summary, locale: .current).recoveryNote {
                Text(note + (summary?.recovery == nil ? "." : ". Umbra mixes your first nights with typical values, so take it as a hint."))
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            if let zone {
                VStack(spacing: 4) {
                    Text(zoneTitle(zone))
                        .font(.umbraWide(15, .bold))
                        .foregroundStyle(Theme.recovery(zone))
                    Text(zoneNote(zone))
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }

            StatPanel {
                ForEach([DashboardMetric.hrv, .restingHeartRate, .breathing, .sleepPerformance], id: \.self) { metric in
                    let row = DashboardRow.make(metric, today: summary, history: history, locale: .current)
                    StatRow(symbol: metric.symbol, title: metric.title, value: row.value, average: row.average, trend: row.trend, isGood: row.isGood)
                }
            }
            .accessibilityIdentifier("recoveryContributors")

            if let target = Insights.strainTarget(recovery: summary?.recovery) {
                InfoLine(title: "Strain target today", value: "\(Int(target.lowerBound))–\(Int(target.upperBound))",
                         note: "How hard to go today to keep improving without digging a hole.")
            }

            WeekChart(title: "RECOVERY", days: all, color: Theme.jade) { $0.recovery }
            WeekChart(title: "HRV (ms)", days: all, color: Theme.accent) { $0.hrv }

            Text("Recovery weighs last night's HRV and resting heart rate against your own normal, with sleep and breathing rate. Green 67–100, yellow 34–66, red 0–33.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }

    private func zoneTitle(_ zone: RecoveryZone) -> String {
        switch zone {
        case .green: return "Ready to perform"
        case .yellow: return "Maintaining"
        case .red: return "Needs rest"
        }
    }

    private func zoneNote(_ zone: RecoveryZone) -> String {
        switch zone {
        case .green: return "Your body is well recovered. A good day to push."
        case .yellow: return "Recovered enough for steady, moderate training."
        case .red: return "Your body is under strain. Go easy and stretch."
        }
    }
}

private struct FactorRow: View {
    let name: String
    let unit: String
    let value: Double?
    var decimals = 0
    let comparison: Insights.Comparison?
    /// nil when neither direction is better.
    let higherIsBetter: Bool?

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer()
            if let comparison, abs(comparison.share) >= 0.01 {
                let up = comparison.difference > 0
                let good = higherIsBetter.map { $0 == up }
                let color = good == nil ? Theme.mist : (good! ? Theme.jade : Theme.crimson)
                HStack(spacing: 2) {
                    Image(systemName: up ? "arrow.up" : "arrow.down")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(Int((abs(comparison.share) * 100).rounded()))%")
                        .font(.umbraNumber(12))
                }
                .foregroundStyle(color)
            }
            Text(value.map { "\(number($0)) \(unit)" } ?? "—")
                .font(.umbraNumber(16))
                .foregroundStyle(Theme.paper)
            if let comparison {
                Text("/ \(number(comparison.average))")
                    .font(.umbraNumber(14))
                    .foregroundStyle(Theme.mist)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
        .accessibilityElement(children: .combine)
    }

    private func number(_ value: Double) -> String {
        decimals == 0 ? "\(Int(value.rounded()))" : Format.oneDecimal(value)
    }
}

// MARK: Strain

private struct StrainDetailContent: View {
    let summary: DaySummary?
    let history: [DaySummary]

    var body: some View {
        let all = [summary].compactMap { $0 } + history
        VStack(alignment: .leading, spacing: 28) {
            BigRing(fraction: (summary?.dayStrain ?? 0) / 21, value: Format.oneDecimal(summary?.dayStrain),
                    label: "STRAIN", color: Theme.indigo)

            StatPanel {
                ForEach([DashboardMetric.hrZones13, .hrZones45, .strengthTime, .steps], id: \.self) { metric in
                    let row = DashboardRow.make(metric, today: summary, history: history, locale: .current)
                    StatRow(symbol: metric.symbol, title: metric.title, value: row.value, average: row.average, trend: row.trend, isGood: row.isGood)
                }
            }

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
    @Environment(AppModel.self) private var model
    let summary: DaySummary?

    var body: some View {
        let points = shownPoints
        let latest = points.last
        VStack(alignment: .leading, spacing: 30) {
            VStack(spacing: 10) {
                Text(Format.oneDecimal(latest?.value))
                    .font(.umbraNumber(54))
                    .foregroundStyle(Theme.paper)
                if let latest {
                    Text(StressMonitor.level(for: latest.value).rawValue.uppercased())
                        .font(.umbraWide(13, .bold))
                        .tracking(1.6)
                        .foregroundStyle(Theme.stress(latest.value))
                }
                StressGauge(score: latest?.value)
                    .frame(width: 200)
                Text(latest.map { "\(isToday ? "NOW" : "LAST READING") · \(minuteClock($0.minuteOfDay))" } ?? "STRESS (0–3)")
                    .umbraLabelStyle()
            }
            .frame(maxWidth: .infinity)

            if points.isEmpty {
                Text("No stress readings for this day yet.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            } else {
                Chart {
                    RuleMark(y: .value("Medium", 1)).foregroundStyle(Theme.amber.opacity(0.35)).lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    RuleMark(y: .value("High", 2)).foregroundStyle(Theme.crimson.opacity(0.35)).lineStyle(StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                    ForEach(points) { point in
                        AreaMark(x: .value("Time", point.minuteOfDay), y: .value("Stress", point.value))
                            .foregroundStyle(LinearGradient(colors: [Theme.crimson.opacity(0.3), Theme.amber.opacity(0.2), Theme.jade.opacity(0.15)],
                                                            startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Time", point.minuteOfDay), y: .value("Stress", point.value))
                            .foregroundStyle(Theme.paper)
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                            .interpolationMethod(.monotone)
                    }
                }
                .chartYScale(domain: 0...3)
                .chartXScale(domain: 0...1440)
                .chartPlotStyle { $0.clipped() }
                .chartXAxis {
                    AxisMarks(values: [0, 360, 720, 1080, 1440]) { value in
                        AxisValueLabel { Text(minuteClock(value.as(Int.self) ?? 0)).foregroundStyle(Theme.mist) }
                    }
                }
                .chartYAxis {
                    AxisMarks(values: [0, 1, 2, 3]) { _ in AxisGridLine().foregroundStyle(Theme.hairline); AxisValueLabel() }
                }
                .frame(height: 200)

                if let rows = StressBreakdown.make(points) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("TIME IN STRESS").umbraLabelStyle()
                            Spacer()
                            Text("TIME").umbraLabelStyle().frame(width: 56, alignment: .trailing)
                            Text("%").umbraLabelStyle().frame(width: 44, alignment: .trailing)
                        }
                        .padding(.bottom, 4)
                        ForEach(rows) { row in
                            ShareRow(row: row, color: row.title == "Low" ? Theme.jade : row.title == "Medium" ? Theme.amber : Theme.crimson)
                        }
                    }
                    .accessibilityIdentifier("stressTimes")
                }

                MetricGrid(items: [
                    ("Average", Format.oneDecimal(Statistics.mean(points.map(\.value)))),
                    ("Peak", points.max { $0.value < $1.value }.map { "\(Format.oneDecimal($0.value)) at \(minuteClock($0.minuteOfDay))" } ?? "—"),
                    ("Calmest", points.min { $0.value < $1.value }.map { minuteClock($0.minuteOfDay) } ?? "—"),
                    ("Readings", "\(points.count)")
                ])
            }
            Text("Stress compares your heart rate and HRV while you're not moving with your own normal. 0–1 is low, 1–2 medium, 2–3 high. Workouts and sleep don't count.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }

    private var isToday: Bool { summary?.day == model.today }

    /// For today, only up to now.
    private var shownPoints: [StressPoint] {
        let points = summary?.stress ?? []
        guard isToday else { return points }
        let parts = model.calendar.dateComponents([.hour, .minute], from: Date())
        let now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return points.filter { $0.minuteOfDay <= now }
    }

    private func minuteClock(_ minute: Int) -> String {
        let date = model.calendar.startOfDay(for: Date()).addingTimeInterval(Double(min(minute, 1439)) * 60)
        if minute >= 1440 { return AppModel.uses24HourClock ? "24:00" : "12:00 AM" }
        return Format.clock(date, timeZone: model.calendar.timeZone, uses24Hour: AppModel.uses24HourClock)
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

/// WHOOP's big ring: the number and its name inside, the ring thick and calm.
private struct BigRing: View {
    let fraction: Double
    let value: String
    let label: String
    let color: Color
    @State private var shown: Double = 0

    var body: some View {
        ZStack {
            Circle().stroke(Theme.hairline, lineWidth: 16)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(color, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 6) {
                Text(value)
                    .font(.umbraNumber(64))
                    .foregroundStyle(Theme.paper)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(label)
                    .font(.umbraWide(12, .bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                    .multilineTextAlignment(.center)
            }
            .padding(36)
        }
        .frame(width: 240, height: 240)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { shown = min(1, max(0, fraction)) } }
        .onChange(of: fraction) { _, new in withAnimation(.easeOut(duration: 0.5)) { shown = min(1, max(0, new)) } }
    }
}

/// The rounded panel under a ring: lines split by hairlines, then a small legend.
private struct StatPanel<Content: View>: View {
    var legend: String? = "Today vs. last 30 days"
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            _VariadicView.Tree(DividedLayout()) { content() }
            if let legend {
                HStack(spacing: 8) {
                    HStack(spacing: 1) {
                        Image(systemName: "arrowtriangle.up.fill").foregroundStyle(Theme.connected)
                        Image(systemName: "arrowtriangle.down.fill").foregroundStyle(Theme.orange)
                    }
                    .font(.system(size: 8))
                    Text(legend).font(.umbraWide(12, .medium)).foregroundStyle(Theme.paper)
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .padding(.top, 10)
            }
        }
        .padding(16)
        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct DividedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(spacing: 0) {
            ForEach(children) { child in
                child
                if child.id != children.last?.id {
                    Rectangle().fill(Theme.hairline).frame(height: 0.5)
                }
            }
        }
    }
}

/// A sleep contributor: name, a three-step poor / sufficient / optimal bar, and the percent.
private struct ContributorRow: View {
    let symbol: String
    let title: String
    let percent: Double?
    /// Higher is better unless false (high sleep stress).
    var higherIsBetter = true

    var body: some View {
        let level = Self.level(percent, higherIsBetter: higherIsBetter)
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16, weight: .light)).foregroundStyle(Theme.mist).frame(width: 24)
            Text(title.uppercased())
                .font(.umbraWide(11, .bold)).tracking(0.8).foregroundStyle(Theme.paper)
                .lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            HStack(spacing: 3) {
                ForEach(0..<3) { step in
                    Capsule()
                        .fill(level == step ? [Theme.orange, Theme.mist, Theme.connected][step] : Theme.hairline)
                        .frame(width: 18, height: 3)
                }
            }
            Text(percent.map { "\(Int($0.rounded()))%" } ?? "—")
                .font(.umbraNumber(24))
                .foregroundStyle(Theme.paper)
                .frame(width: 66, alignment: .trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    /// 0 poor, 1 sufficient, 2 optimal (WHOOP: under 70 poor, 70–84 sufficient, 85+ optimal).
    static func level(_ percent: Double?, higherIsBetter: Bool) -> Int? {
        guard let percent else { return nil }
        if higherIsBetter { return percent >= 85 ? 2 : percent >= 70 ? 1 : 0 }
        return percent <= 10 ? 2 : percent <= 25 ? 1 : 0
    }
}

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

    private static func span(_ dates: [Date]) -> ClosedRange<Date> {
        let last = dates.max() ?? Date()
        let end = Calendar.current.date(byAdding: .day, value: 1, to: last) ?? last
        let week = Calendar.current.date(byAdding: .day, value: -7, to: end) ?? last
        return min(dates.min() ?? week, week)...end
    }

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
            if points.isEmpty {
                Text("No days with data yet.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
            } else {
                Chart(points, id: \.0) { point in
                    BarMark(x: .value("Day", point.0, unit: .day), y: .value(title, point.1))
                        .foregroundStyle(color.gradient)
                        .cornerRadius(3)
                }
                // At least a full week, also when only one day has data.
                .chartXScale(domain: Self.span(points.map(\.0)))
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
