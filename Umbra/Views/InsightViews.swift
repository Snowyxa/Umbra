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
                    label: "SLEEP PERFORMANCE", color: Theme.moon)

            if let slept = summary?.sleepHours {
                HStack(spacing: 0) {
                    HeadlineFact(title: "HOURS OF SLEEP", value: Format.hoursMinutes(slept))
                    HeadlineFact(title: "SLEEP NEEDED", value: Format.hoursMinutes(summary?.sleepNeedHours))
                    if let sleep = summary?.sleep, let restorative = SleepStageBreakdown.restorativeMinutes(sleep) {
                        HeadlineFact(title: "RESTORATIVE", value: Format.hoursMinutes(Double(restorative) / 60))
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
                            Text("SLEEP STAGES").umbraLabelStyle()
                            Spacer()
                            Text("TIME").umbraLabelStyle().frame(width: 56, alignment: .trailing)
                            Text("%").umbraLabelStyle().frame(width: 44, alignment: .trailing)
                        }
                        .padding(.bottom, 4)
                        ForEach(rows) { row in
                            ShareRow(row: row, color: SleepColors.color(forTitle: row.title))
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
}

/// Stage colours: awake bright, then light, REM and deep from light to deep blue.
enum SleepColors {
    static let awake = Theme.paper.opacity(0.85)
    static let light = Theme.moon
    static let rem = Color(hex: 0xB3A2F2)
    static let deep = Color(hex: 0x4E6FD6)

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

/// One line of a time table: colour dot, name, a bar for the share, time and percent.
private struct ShareRow: View {
    let row: TimeShare
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(row.title)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Theme.paper)
                .frame(width: 92, alignment: .leading)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    Capsule().fill(color.opacity(0.85))
                        .frame(width: max(row.minutes > 0 ? 4 : 0, proxy.size.width * Double(row.percent) / 100))
                }
            }
            .frame(height: 6)
            Text(Format.hoursMinutes(Double(row.minutes) / 60))
                .font(.umbraNumber(15))
                .foregroundStyle(Theme.paper)
                .frame(width: 56, alignment: .trailing)
            Text("\(row.percent)%")
                .font(.umbraNumber(15))
                .foregroundStyle(Theme.mist)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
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

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("TODAY VS YOUR 30-DAY NORMAL").umbraLabelStyle()
                    Spacer()
                }
                .padding(.bottom, 6)
                FactorRow(name: "HRV", unit: "ms", value: summary?.hrv, comparison: Insights.compare(summary?.hrv, with: history, \.hrv, days: 30), higherIsBetter: true)
                FactorRow(name: "Resting heart rate", unit: "bpm", value: summary?.restingHeartRate,
                          comparison: Insights.compare(summary?.restingHeartRate, with: history, \.restingHeartRate, days: 30), higherIsBetter: false)
                FactorRow(name: "Respiratory rate", unit: "rpm", value: summary?.respiratoryRate, decimals: 1,
                          comparison: Insights.compare(summary?.respiratoryRate, with: history, \.respiratoryRate, days: 30), higherIsBetter: nil)
                FactorRow(name: "Sleep performance", unit: "%", value: summary?.sleepPerformance,
                          comparison: Insights.compare(summary?.sleepPerformance, with: history, \.sleepPerformance, days: 30), higherIsBetter: true)
                if summary?.skinTemperature != nil {
                    FactorRow(name: "Skin temperature", unit: "°C", value: summary?.skinTemperature, decimals: 1,
                              comparison: Insights.compare(summary?.skinTemperature, with: history, \.skinTemperature, days: 30), higherIsBetter: nil)
                }
            }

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

/// A large ring with the number inside, like the top of WHOOP's detail pages.
private struct BigRing: View {
    let fraction: Double
    let value: String
    let label: String
    let color: Color
    @State private var shown: Double = 0

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle().stroke(Theme.hairline, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: shown)
                    .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value)
                    .font(.umbraNumber(44))
                    .foregroundStyle(Theme.paper)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(24)
            }
            .frame(width: 170, height: 170)
            Text(label).umbraLabelStyle()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { shown = min(1, max(0, fraction)) } }
        .onChange(of: fraction) { _, new in withAnimation(.easeOut(duration: 0.5)) { shown = min(1, max(0, new)) } }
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
