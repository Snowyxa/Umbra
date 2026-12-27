import Charts
import SwiftUI
import UmbraKit

// MARK: - Model helpers

extension AppModel {
    /// "My Dashboard" for the day on screen: each chosen metric against your usual.
    var dashboardRows: [DashboardRow] {
        let day = selectedDay
        let today = summary(for: day)
        let history = history(before: day, days: 34)
        return settings.dashboardMetrics.map { DashboardRow.make($0, today: today, history: history, locale: .current) }
    }

    /// One bar per day, ending on the day on screen.
    func series(_ metric: DashboardMetric, days: Int) -> MetricSeries {
        MetricSeries.make(metric, endingOn: selectedDay, count: days, calendar: calendar) { summary(for: $0) }
    }
}

// MARK: - Strain & Recovery, last 7 days

/// WHOOP's Strain & Recovery chart: recovery % as coloured dots on a grey line (right scale),
/// strain as a blue line (left scale, 0–21), one column per day, the day on screen highlighted.
struct StrainRecoveryWeekCard: View {
    struct Day: Identifiable {
        let day: DayKey
        let recovery: Double?
        let zone: RecoveryZone?
        let strain: Double?
        var id: DayKey { day }
    }

    let days: [Day]
    let selected: DayKey
    let calendar: Calendar

    var body: some View {
        // One formatter for the whole chart: making one is slow, and every dot needs its day.
        let formatter = DateFormatter.english("EEE\nd", calendar)
        let label: (DayKey) -> String = { formatter.string(from: $0.startDate(in: calendar)) }
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("STRAIN & RECOVERY").umbraLabelStyle()
                Spacer()
                Chevron()
            }
            Chart {
                if let picked = days.first(where: { $0.day == selected }) {
                    RectangleMark(x: .value("Day", label(picked.day)), yStart: .value("Low", -8), yEnd: .value("High", 112))
                        .foregroundStyle(Theme.cardRaised.opacity(0.9))
                }
                ForEach(days) { day in
                    if let recovery = day.recovery {
                        LineMark(x: .value("Day", label(day.day)), y: .value("Value", recovery), series: .value("Line", "Recovery"))
                            .foregroundStyle(Theme.mist.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                        PointMark(x: .value("Day", label(day.day)), y: .value("Value", recovery))
                            .symbol { Circle().stroke(Theme.recovery(day.zone), lineWidth: 2.5).background(Circle().fill(Theme.card)).frame(width: 11, height: 11) }
                            .annotation(position: isRecoveryOnTop(day) ? .top : .bottom, spacing: 4) {
                                Text(Format.percent(recovery))
                                    .font(.umbraWide(11, .bold))
                                    .foregroundStyle(Theme.recovery(day.zone))
                            }
                    }
                }
                ForEach(days) { day in
                    if let strain = day.strain {
                        let y = strain / Strain.maximum * 100
                        LineMark(x: .value("Day", label(day.day)), y: .value("Value", y), series: .value("Line", "Strain"))
                            .foregroundStyle(Theme.indigo)
                            .lineStyle(StrokeStyle(lineWidth: 1.5))
                        PointMark(x: .value("Day", label(day.day)), y: .value("Value", y))
                            .symbol { Circle().stroke(Theme.indigo, lineWidth: 2.5).background(Circle().fill(Theme.card)).frame(width: 11, height: 11) }
                            .annotation(position: isRecoveryOnTop(day) ? .bottom : .top, spacing: 4) {
                                Text(Format.oneDecimal(strain))
                                    .font(.umbraWide(11, .bold))
                                    .foregroundStyle(Theme.indigo)
                            }
                    }
                }
            }
            .chartXScale(domain: days.map { label($0.day) })
            .chartYScale(domain: -8...112)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 33.3, 66.7, 100]) { value in
                    AxisGridLine().foregroundStyle(Theme.hairline)
                    AxisValueLabel {
                        Text("\(Int(((value.as(Double.self) ?? 0) / 100 * Strain.maximum).rounded()))")
                            .foregroundStyle(Theme.indigo)
                    }
                }
                AxisMarks(position: .trailing, values: [0, 33.3, 66.7, 100]) { value in
                    AxisValueLabel {
                        let percent = Int((value.as(Double.self) ?? 0).rounded())
                        Text("\(percent)%").foregroundStyle(percent >= 67 ? Theme.jade : percent >= 34 ? Theme.amber : Theme.crimson)
                    }
                }
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel(centered: true) {
                        Text(value.as(String.self) ?? "")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Theme.mist)
                    }
                }
            }
            .frame(height: 220)
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("strainRecoveryCard")
    }

    /// The higher dot gets its number above, the lower one below, so they never print over each other.
    private func isRecoveryOnTop(_ day: Day) -> Bool {
        guard let recovery = day.recovery, let strain = day.strain else { return day.recovery != nil }
        return recovery >= strain / Strain.maximum * 100
    }
}

private extension DateFormatter {
    /// English day names in the calendar's own time zone.
    static func english(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }
}

extension AppModel {
    /// The 7 days ending on the day on screen, for the Strain & Recovery chart.
    var strainRecoveryWeek: [StrainRecoveryWeekCard.Day] {
        (0..<7).reversed().map { back in
            let day = selectedDay.adding(days: -back, calendar: calendar)
            let summary = summary(for: day)
            return .init(day: day, recovery: summary?.recovery, zone: summary?.recoveryZone, strain: summary?.dayStrain)
        }
    }
}

// MARK: - My Dashboard

/// WHOOP's "My Dashboard": one line per metric, today's value with an arrow against your usual
/// (small grey number under it). Tap a line for its days; Customize picks the lines.
struct MyDashboardSection: View {
    let rows: [DashboardRow]
    let onCustomize: () -> Void
    let onSelect: (DashboardMetric) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("My Dashboard")
                    .font(.umbraWide(22, .bold))
                    .foregroundStyle(Theme.paper)
                Spacer()
                Button(action: onCustomize) {
                    HStack(spacing: 6) {
                        Text("CUSTOMIZE").font(.umbraLabel).tracking(1.4)
                        Image(systemName: "pencil").font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.onColor)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(LinearGradient(colors: [Theme.accent.opacity(Theme.isLight ? 1 : 0.55), Theme.indigo.opacity(0.85)],
                                               startPoint: .leading, endPoint: .trailing),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("customizeDashboard")
            }
            .padding(.bottom, 4)

            ForEach(rows) { row in
                Button { onSelect(row.metric) } label: {
                    StatRow(row: row)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dashboard-\(row.metric.rawValue)")
            }
        }
    }
}

/// One WHOOP-style line: icon, spaced capitals, big number with a small arrow, and your usual
/// (grey) under the number. Used by My Dashboard and the Recovery / Strain pages.
struct StatRow: View {
    let row: DashboardRow

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: row.metric.symbol)
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(Theme.mist)
                .frame(width: 28)
            Text(row.metric.title.uppercased())
                .font(.umbraWide(12, .bold))
                .tracking(1.8)
                .foregroundStyle(Theme.paper)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                HStack(alignment: .center, spacing: 8) {
                    Text(row.value)
                        .font(.umbraNumber(30))
                        .foregroundStyle(Theme.paper)
                    TrendArrow(trend: row.trend, isGood: row.isGood)
                        .frame(width: 12)
                }
                Text(row.average)
                    .font(.umbraNumber(15))
                    .foregroundStyle(Theme.mist)
                    .padding(.trailing, 20)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(row.metric.title), \(row.value), usual \(row.average)")
    }
}

struct TrendArrow: View {
    let trend: DashboardRow.Trend?
    let isGood: Bool?

    var body: some View {
        switch trend {
        case .up?, .down?:
            Image(systemName: trend == .up ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                .font(.system(size: 10))
                .foregroundStyle(isGood.map { $0 ? Theme.connected : Theme.orange } ?? Theme.mist)
        case .flat?:
            // The same as usual.
            Image(systemName: "equal.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
        case nil:
            Color.clear
        }
    }
}

// MARK: - One metric, day by day

/// Tap a dashboard line: a bar per day (7 or 30), the average as a dashed line through them,
/// and the numbers that matter underneath.
struct DashboardMetricView: View {
    @Environment(AppModel.self) private var model
    let metric: DashboardMetric
    @State private var range = 7

    var body: some View {
        let series = model.series(metric, days: range)
        let row = DashboardRow.make(metric, today: model.selectedSummary, history: model.history(before: model.selectedDay, days: 34), locale: .current)

        DetailPage(title: metric.title.uppercased(), closeID: "closeMetric") {
            VStack(alignment: .leading, spacing: 24) {
                VStack(spacing: 26) {
                    // The number of the day, with room around it.
                    VStack(spacing: 10) {
                        Text(metric.isWeekly ? "LAST 7 DAYS" : model.dayTitle().uppercased()).umbraLabelStyle()
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(row.value)
                                .font(.umbraNumber(68))
                                .foregroundStyle(Theme.paper)
                            if !metric.unit.isEmpty {
                                Text(metric.unit).font(.umbraWide(16, .medium)).foregroundStyle(Theme.mist)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)

                    if metric == .calories, let summary = model.selectedSummary,
                       let resting = summary.restingCalories, let active = summary.activeCalories {
                        HStack(spacing: 0) {
                            compare("RESTING") {
                                Text(metric.format(resting, locale: .current)).font(.umbraNumber(26)).foregroundStyle(Theme.paper)
                            }
                            Text("+").font(.umbraNumber(26)).foregroundStyle(Theme.mist)
                            compare("ACTIVE") {
                                Text(metric.format(active, locale: .current)).font(.umbraNumber(26)).foregroundStyle(Theme.accent)
                            }
                        }
                        .accessibilityIdentifier("calorieSplit")
                    }

                    // Your normal, and how far today is from it.
                    HStack(spacing: 0) {
                        compare(metric.isWeekly ? "USUAL WEEK" : "30-DAY AVERAGE") {
                            Text(row.average).font(.umbraNumber(26)).foregroundStyle(Theme.paper)
                        }
                        Rectangle().fill(Theme.hairline).frame(width: 1, height: 44)
                        compare("DIFFERENCE") {
                            HStack(spacing: 8) {
                                Text(row.change ?? Format.missing).font(.umbraNumber(26)).foregroundStyle(Theme.paper)
                                if row.trend != nil { TrendArrow(trend: row.trend, isGood: row.isGood) }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

                Picker("Range", selection: $range) {
                    Text("Week").tag(7)
                    Text("Month").tag(30)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("metricRange")

                MetricBarChart(metric: metric, series: series, selected: model.selectedDay, calendar: model.calendar, showValues: range == 7)

                VStack(spacing: 0) {
                    line("Average", metric.format(series.average, locale: .current))
                    line("Highest", series.highest.map { "\(metric.format($0.value, locale: .current)) · \(weekday($0.day))" } ?? Format.missing)
                    line("Lowest", series.lowest.map { "\(metric.format($0.value, locale: .current)) · \(weekday($0.day))" } ?? Format.missing)
                    line("Days with data", "\(series.bars.filter { $0.value != nil }.count) of \(series.bars.count)")
                }

                Text(explanation)
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func compare<Value: View>(_ title: String, @ViewBuilder value: () -> Value) -> some View {
        VStack(spacing: 8) {
            Text(title).umbraLabelStyle()
            value()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title.uppercased()).umbraLabelStyle()
            Spacer()
            Text(value).font(.umbraNumber(17)).foregroundStyle(Theme.paper)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
    }

    private func weekday(_ day: DayKey) -> String {
        DateFormatter.english("EEE d MMM", model.calendar).string(from: day.startDate(in: model.calendar))
    }

    private var explanation: String {
        switch metric {
        case .hrv: return "Heart rate variability: how much the time between beats changes, measured during deep sleep. Higher than your normal usually means you're well recovered."
        case .restingHeartRate: return "Your lowest steady heart rate during sleep. Lower than usual is a sign of good recovery and fitness; a jump can mean stress, alcohol, a late meal or getting ill."
        case .steps: return "Counted by your iPhone, plus the steps it missed while your band saw you walk. The band only joins in after about 5 walks with both, so Umbra knows how yours counts."
        case .hrZones13: return "Easy to moderate effort (50–80% of your heart rate reserve), added up over the last 7 days. This is where most endurance is built."
        case .hrZones45: return "Hard effort (80% of your reserve and up), added up over the last 7 days."
        case .strengthTime: return "Time logged as weightlifting."
        case .vo2Max: return "Estimated from your calm awake heart rate and your maximum. It shows after 14 nights, when it's steady enough. A guide to aerobic fitness, not a lab test."
        case .calories: return "Resting is what your body uses just staying alive. Active is the extra from moving. The calories of a workout are already in Active, so don't add them. It's an estimate: best for comparing your days."
        case .breathing: return "Breaths per minute during sleep, from your heart-rate rhythm. Usually very steady; a rise of 1 or more can be an early sign of getting ill."
        case .dayStrain: return "How much your heart worked today, on WHOOP's 0–21 scale."
        case .recovery: return "How ready your body is, from HRV, resting heart rate, sleep and breathing against your own 30-day normal."
        case .sleepHours: return "Time actually asleep, not counting time awake in bed."
        case .restorativeSleep: return "Deep plus REM sleep: the stages where the body repairs and the brain sorts the day."
        case .sleepPerformance: return "Hours slept against the hours you needed, minus up to 10% each for a restless night and for irregular bedtimes."
        case .sleepEfficiency: return "Share of time in bed that you were asleep."
        case .sleepNeeded: return "Your baseline need plus extra for yesterday's strain and recent sleep debt."
        case .timeInBed: return "From lying down to getting up."
        case .bloodOxygen: return "Blood oxygen during sleep, worked out by the band itself. Experimental: it matched WHOOP on one band and not on another. Don't use it for your health."
        case .skinTemperature: return "Average skin temperature during sleep."
        case .bedtime: return "When you went to bed. Going at about the same time every night helps your sleep more than most tricks."
        case .wakeTime: return "When you woke up for the day."
        case .deepSleep: return "The stage in which your body repairs itself. Most of it comes early in the night. An estimate, not a sleep lab."
        case .remSleep: return "The stage in which you dream and your brain sorts the day. Most of it comes late in the night, so a short night costs REM first. An estimate, not a sleep lab."
        case .wakeUps: return "Times you were awake for two minutes or more. A few are normal, and you often don't remember them."
        case .sleepDebt: return "Sleep you missed over the last 7 days, against what you needed. Each bar is what one night was short."
        case .heartDip: return "How much lower your heart beats asleep than awake. A smaller dip than usual can come from a late meal, alcohol, stress or getting ill."
        case .averageStress: return "Your stress line while awake, on average, from 0 to 3. Your own normal is 1. Workouts and walking around are left out."
        case .calmTime: return "Time awake with stress under 1: calmer than your own normal."
        case .activeCalories: return "What moving burned on top of just staying alive. The calories of your workouts are part of it. An estimate: best for comparing your days."
        case .workoutTime: return "All your workouts of the day added up: gym, tennis, running and the rest."
        }
    }
}

struct MetricBarChart: View {
    let metric: DashboardMetric
    let series: MetricSeries
    let selected: DayKey
    let calendar: Calendar
    let showValues: Bool

    /// The whole week (or month) is always on the page, also when only one day has data.
    private var span: ClosedRange<Date> {
        let first = series.bars.first?.day ?? selected
        let last = (series.bars.last?.day ?? selected).adding(days: 1, calendar: calendar)
        return first.startDate(in: calendar)...last.startDate(in: calendar)
    }

    /// Room above the tallest bar for its number.
    private var top: Double {
        let highest = max(series.highest?.value ?? 0, series.average ?? 0)
        if metric.style == .clock { return max(highest, bottom) + 60 }
        return highest > 0 ? highest * 1.2 : 1
    }

    /// Times of day have no zero to start from: those bars start an hour below the earliest one.
    private var bottom: Double { metric.style == .clock ? max(0, (series.lowest?.value ?? 60) - 60) : 0 }

    var body: some View {
        Chart {
            ForEach(series.bars) { bar in
                if bar.value == nil, showValues {
                    // A day without data keeps its place: a low, dim stub.
                    BarMark(x: .value("Day", bar.day.startDate(in: calendar), unit: .day),
                            yStart: .value("Start", bottom), yEnd: .value(metric.title, bottom + (top - bottom) * 0.02))
                        .foregroundStyle(Theme.hairline)
                        .cornerRadius(4)
                }
                if let value = bar.value {
                    BarMark(x: .value("Day", bar.day.startDate(in: calendar), unit: .day),
                            yStart: .value("Start", bottom), yEnd: .value(metric.title, value))
                        .foregroundStyle(bar.day == selected ? Theme.accent : Theme.accent.opacity(0.45))
                        .cornerRadius(4)
                        .annotation(position: .top, spacing: 4) {
                            if showValues {
                                Text(short(value))
                                    .font(.umbraWide(10, .bold))
                                    .foregroundStyle(Theme.paper)
                            }
                        }
                }
            }
            if let average = series.average {
                RuleMark(y: .value("Average", average))
                    .foregroundStyle(Theme.paper.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("AVG \(metric.format(average, locale: .current))")
                            .font(.umbraWide(10, .bold))
                            .foregroundStyle(Theme.paper.opacity(0.8))
                    }
            }
        }
        .chartXScale(domain: span)
        .chartYScale(domain: bottom...top)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: showValues ? 1 : 7)) { _ in
                AxisValueLabel(format: showValues ? .dateTime.weekday(.abbreviated) : .dateTime.day().month(.abbreviated), centered: true)
                    .foregroundStyle(Theme.mist)
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: metric.style == .clock ? .stride(by: 60.0) : .automatic) { value in
                AxisGridLine().foregroundStyle(Theme.hairline)
                AxisValueLabel {
                    if let number = value.as(Double.self) { Text(short(number)).foregroundStyle(Theme.mist) }
                }
            }
        }
        .frame(height: 240)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("metricBars")
    }

    /// Bar labels stay short: 14k, 1:44, 81%.
    private func short(_ value: Double) -> String {
        if metric.style == .integer, value >= 10_000 {
            return "\(Format.oneDecimal(value / 1000).replacingOccurrences(of: ".0", with: ""))k"
        }
        return metric.format(value, locale: .current)
    }
}

// MARK: - Customize

/// Pick the dashboard lines: tap one on the dashboard to take it off, tap one below to add it,
/// drag the handles to change the order.
struct CustomizeDashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: [DashboardMetric] = []

    private var hasBloodOxygen: Bool {
        model.healthState.metrics.contains { $0.title == "SPO₂" && $0.status != .unavailable }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(chosen) { metric in
                        Button { withAnimation { chosen.removeAll { $0 == metric } } } label: {
                            row(metric, icon: "minus.circle.fill", tint: Theme.mist)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Theme.card)
                    }
                    .onMove { chosen.move(fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text("ON YOUR DASHBOARD").umbraLabelStyle()
                }

                ForEach(DashboardMetric.Group.allCases, id: \.self) { group in
                    let rest = DashboardMetric.choices(group, without: chosen, hasBloodOxygen: hasBloodOxygen)
                    if !rest.isEmpty {
                        Section {
                            ForEach(rest) { metric in
                                Button { withAnimation { chosen.append(metric) } } label: {
                                    row(metric, icon: "plus", tint: Theme.paper)
                                }
                                .buttonStyle(.plain)
                                .listRowBackground(Theme.card)
                                .accessibilityIdentifier("add-\(metric.rawValue)")
                            }
                        } header: {
                            Text("ADD: \(group.rawValue.uppercased())").umbraLabelStyle()
                        }
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(Theme.ink.ignoresSafeArea())
            .navigationTitle("Customize dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .tint(Theme.accent)
                        .accessibilityLabel("Close")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.settings.dashboardMetrics = chosen
                        dismiss()
                    }
                    .tint(Theme.accent)
                    .accessibilityIdentifier("saveDashboard")
                }
            }
        }
        .onAppear { chosen = model.settings.dashboardMetrics }
        .preferredColorScheme(Theme.colorScheme)
    }

    private func row(_ metric: DashboardMetric, icon: String, tint: Color) -> some View {
        HStack(spacing: 14) {
            Image(systemName: metric.symbol).foregroundStyle(Theme.mist).frame(width: 24)
            Text(metric.title.uppercased())
                .font(.umbraWide(12, .bold))
                .tracking(1.2)
                .foregroundStyle(Theme.paper)
            Spacer()
            Image(systemName: icon).foregroundStyle(tint)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
