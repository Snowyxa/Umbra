import Charts
import SwiftUI
import UmbraKit

/// The Health tab's card: your weight now, and which way it's going.
struct BodyTrendCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let points = BodyTrend.points(model.weighIns)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("BODY").umbraLabelStyle()
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.mist)
            }
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(String(format: "%.1f", points.last?.smoothKg ?? model.profile.weightKg))
                            .font(.umbraNumber(34)).foregroundStyle(Theme.paper)
                        Text("kg").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    }
                    Text(model.weightPerWeek.map(BodyText.perWeek) ?? "Weigh in to see your trend")
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                }
                Spacer(minLength: 0)
                if points.count >= 3 {
                    Chart(points.suffix(30)) { point in
                        LineMark(x: .value("Day", point.date), y: .value("Weight", point.smoothKg))
                            .foregroundStyle(Theme.accent)
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(width: 120, height: 44)
                    .accessibilityHidden(true)
                }
            }
        }
        .umbraCard()
    }
}

enum BodyText {
    /// "Up 0.3 kg a week", "Steady".
    static func perWeek(_ change: Double) -> String {
        abs(change) < 0.05 ? "Steady" : String(format: "%@ %.1f kg a week", change > 0 ? "Up" : "Down", abs(change))
    }

    static func signed(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == 0 ? "0.0" : String(format: "%@%.1f", rounded > 0 ? "+" : "−", abs(rounded))
    }
}

/// Weight, fat and muscle over time, next to how much you trained and ate.
struct BodyTrendView: View {
    @Environment(AppModel.self) private var model
    @State private var measure: Measure = .weight
    @State private var days = 90
    @State private var logging = false
    @State private var showMore = false

    enum Measure: String, CaseIterable {
        case weight = "Weight", muscle = "Muscle", fat = "Fat"

        func kg(_ entry: WeighIn) -> Double? {
            switch self {
            case .weight: return entry.weightKg
            case .muscle: return entry.composition.muscleKg(weightKg: entry.weightKg)
            case .fat: return entry.composition.fatKg(weightKg: entry.weightKg)
            }
        }
    }

    var body: some View {
        let since = Date().addingTimeInterval(-Double(days) * 86400)
        // The smoothing works on any series of kilograms, so fat and muscle use it too.
        let series = BodyTrend.points(model.weighIns.compactMap { entry in
            measure.kg(entry).map { WeighIn(date: entry.date, weightKg: $0) }
        }).filter { $0.date >= since }
        let change = BodyTrend.weeklyChange(model.weighIns, now: Date(), value: measure.kg)
        let weeks = model.bodyWeeks

        DetailPage(title: "BODY", closeID: "closeBody") {
            VStack(alignment: .leading, spacing: 30) {
                VStack(spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(series.last.map { String(format: "%.1f", $0.smoothKg) } ?? Format.missing)
                            .font(.umbraNumber(60)).foregroundStyle(Theme.paper)
                        Text("kg").font(.umbraWide(16, .medium)).foregroundStyle(Theme.mist)
                    }
                    Text(change.map(BodyText.perWeek) ?? "Three weigh-ins over a week show your trend")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                }
                .frame(maxWidth: .infinity)

                WeighMoment(moment: model.weighInMoment)

                // Weight is the point. Fat and muscle only show up once your scale gave you some.
                if model.weighIns.contains(where: { !$0.composition.isEmpty }) {
                    Picker("Measure", selection: $measure) {
                        ForEach(Measure.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("bodyMeasure")
                }

                chart(series, from: since)

                Picker("Range", selection: $days) {
                    Text("Month").tag(30)
                    Text("3 months").tag(90)
                    Text("Year").tag(365)
                }
                .pickerStyle(.segmented)

                Button { logging = true } label: {
                    Text("LOG WEIGHT")
                        .font(.umbraWide(14)).tracking(1.4)
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("logWeight")

                BodyNumbers()

                if !model.weighIns.isEmpty { log }

                DisclosureGroup(isExpanded: $showMore) {
                    VStack(alignment: .leading, spacing: 30) {
                        energy
                        weekTable(weeks)
                        Text("A gym scale's fat and muscle numbers jump with how much you drank, so look at weeks, not days.")
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 20)
                } label: {
                    Text("FOOD, TRAINING AND WEIGHT").umbraLabelStyle()
                }
                .tint(Theme.mist)
            }
        }
        .sheet(isPresented: $logging) {
            LogWeightSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }

    // MARK: Chart

    @ViewBuilder
    private func chart(_ series: [BodyTrend.Point], from since: Date) -> some View {
        if series.isEmpty {
            Text(measure == .weight ? "No weigh-ins in this time." : "Add \(measure.rawValue.lowercased()) % when you log your weight.")
                .font(.umbraWide(14, .medium))
                .foregroundStyle(Theme.mist)
                .frame(maxWidth: .infinity, minHeight: 160)
        } else {
            let values = series.flatMap { [$0.weightKg, $0.smoothKg] }
            let low = (values.min() ?? 0) - 0.5, high = (values.max() ?? 1) + 0.5
            Chart(series) { point in
                PointMark(x: .value("Day", point.date), y: .value("Weigh-in", point.weightKg))
                    // Morning numbers are bright, the ones after food and water dim.
                    .foregroundStyle(Theme.mist.opacity(WeighInTiming.isGood(point.date, wokeAt: nil, calendar: model.calendar) ? 0.8 : 0.3))
                    .symbolSize(22)
                LineMark(x: .value("Day", point.date), y: .value("Trend", point.smoothKg))
                    .foregroundStyle(Theme.accent)
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .chartXScale(domain: since...Date())
            .chartYScale(domain: low...high)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Theme.mist)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine().foregroundStyle(Theme.hairline)
                    AxisValueLabel().foregroundStyle(Theme.mist)
                }
            }
            .frame(height: 220)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("bodyChart")
        }
    }

    // MARK: Food against burn

    @ViewBuilder
    private var energy: some View {
        if let change = model.weightPerWeek {
            let balance = (BodyTrend.dailyBalance(weeklyChangeKg: change) / 10).rounded() * 10
            VStack(alignment: .leading, spacing: 14) {
                Text("FOOD AGAINST BURN").umbraLabelStyle()
                HStack(alignment: .top) {
                    figure("Balance", (balance > 0 ? "+" : balance < 0 ? "−" : "") + "\(Int(abs(balance)))", "kcal a day")
                    if let burn = model.usualBurn {
                        figure("You burn", "\(Int((burn / 10).rounded() * 10))", "kcal a day")
                        figure("You eat about", "\(Int(((burn + balance) / 10).rounded() * 10))", "kcal a day")
                    }
                }
                Text("Worked out from your weight, so you don't have to count: 1 kg is worth about 7,700 kcal. It's a rough estimate, better the longer you weigh in.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func figure(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist).lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.umbraNumber(24)).foregroundStyle(Theme.paper)
            Text(unit).font(.umbraWide(11, .medium)).foregroundStyle(Theme.mist)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Week by week

    private func weekTable(_ weeks: [BodyTrend.Week]) -> some View {
        let most = Double(max(60, weeks.map(\.trainingMinutes).max() ?? 60))
        return VStack(alignment: .leading, spacing: 0) {
            Text("TRAINING AND WEIGHT, WEEK BY WEEK").umbraLabelStyle().padding(.bottom, 10)
            ForEach(weeks.reversed()) { week in
                HStack(spacing: 12) {
                    Text(shortDate(week.start))
                        .font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
                        .frame(width: 54, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.hairline)
                            Capsule().fill(Theme.indigo)
                                .frame(width: week.trainingMinutes == 0 ? 0 : max(6, geometry.size.width * Double(week.trainingMinutes) / most))
                        }
                    }
                    .frame(height: 6)
                    Text(Format.hoursMinutes(Double(week.trainingMinutes) / 60))
                        .font(.umbraNumber(15)).foregroundStyle(Theme.paper)
                        .frame(width: 46, alignment: .trailing)
                    Text(week.weightChange.map { BodyText.signed($0) + " kg" } ?? Format.missing)
                        .font(.umbraNumber(15)).foregroundStyle(week.weightChange == nil ? Theme.mist : Theme.paper)
                        .frame(width: 64, alignment: .trailing)
                }
                .padding(.vertical, 11)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Week of \(shortDate(week.start)), \(week.trainingMinutes) minutes of training, \(week.meals) meals logged, weight \(week.weightChange.map(BodyText.signed) ?? "unknown")")
            }
            Text(insight(weeks))
                .font(.umbraWide(13, .medium))
                .foregroundStyle(Theme.paper)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }

    private func insight(_ weeks: [BodyTrend.Week]) -> String {
        let meals = weeks.last.map(\.meals) ?? 0
        let mealText = meals > 0 ? " You logged \(meals) \(meals == 1 ? "meal" : "meals") from Kitchen this week." : ""
        guard let result = BodyTrend.comparison(weeks) else {
            return "After about 5 weeks with a weigh-in, Umbra compares your busy training weeks with the quiet ones." + mealText
        }
        return "In weeks with more than \(Format.hoursMinutes(Double(result.averageMinutes) / 60)) h of training your weight changed \(BodyText.signed(result.busyWeeks)) kg on average, in quieter weeks \(BodyText.signed(result.lightWeeks)) kg." + mealText
    }

    private func shortDate(_ day: DayKey) -> String {
        day.startDate(in: model.calendar).formatted(.dateTime.day().month(.abbreviated))
    }

    // MARK: Weigh-ins

    private var log: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("LAST WEIGH-INS").umbraLabelStyle().padding(.bottom, 4)
            ForEach(model.weighIns.suffix(8).reversed()) { entry in
                HStack {
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                        .font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                    Spacer()
                    Text(String(format: "%.1f kg", entry.weightKg)).font(.umbraNumber(17)).foregroundStyle(Theme.paper)
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
                .contextMenu {
                    Button(role: .destructive) { withAnimation(.snappy) { model.removeWeighIn(entry) } } label: { Label("Remove", systemImage: "trash") }
                }
                RowDivider()
            }
            Text("Hold a weigh-in to remove it.").font(.footnote).foregroundStyle(Theme.mist).padding(.top, 10)
        }
    }
}

/// When to step on the scale, with a small sun that lights up when it's a good moment.
private struct WeighMoment: View {
    let moment: WeighInTiming.Moment

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: moment == .now ? "sun.max.fill" : moment == .done ? "checkmark" : "sunrise")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(moment == .now ? Theme.amber : moment == .done ? Theme.connected : Theme.mist)
                .symbolEffect(.bounce, value: moment)
                .frame(width: 28)
            Text(WeighInTiming.text(moment))
                .font(.umbraWide(14, .medium))
                .foregroundStyle(Theme.paper)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weighMoment")
    }
}

/// Weight, and what the scale says about fat, muscle and bone if it does.
private struct LogWeightSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var weight = 75.0
    @State private var fat = ""
    @State private var muscle = ""
    @State private var bone = ""
    @State private var showMore = false

    var body: some View {
        // Last time's numbers show as a hint, in grey. Only what you type is saved.
        let last = model.profile.bodyComposition
        let composition = BodyComposition(fatPercent: number(fat), musclePercent: number(muscle), bonePercent: number(bone))
        ScrollView {
            VStack(spacing: 20) {
                Text("Today's weight").font(.umbraWide(17, .semibold)).foregroundStyle(Theme.paper).padding(.top, 28)
                // Two short wheels: one with every 0.1 kg had 1,101 rows and opened slowly.
                HStack(spacing: 0) {
                    Picker("Kilograms", selection: kilos) {
                        ForEach(40...150, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Picker("Tenths", selection: tenths) {
                        ForEach(0...9, id: \.self) { Text(".\($0) kg").tag($0) }
                    }
                }
                .pickerStyle(.wheel)
                .frame(height: 130)

                if model.weighInMoment == .tomorrow {
                    Text("Food and water can add 1 to 2 kg by now. It counts, but a morning number says more.")
                        .font(.footnote).foregroundStyle(Theme.mist).multilineTextAlignment(.center)
                }

                DisclosureGroup(isExpanded: $showMore) {
                    HStack(spacing: 12) {
                        field("Fat %", $fat, last?.fatPercent)
                        field("Muscle %", $muscle, last?.musclePercent)
                        field("Bone %", $bone, last?.bonePercent)
                    }
                    .padding(.top, 12)
                } label: {
                    Text("More from your scale").font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                }
                .tint(Theme.mist)
                if !composition.isValid {
                    Text("Check the percentages: these can't be right.").font(.footnote).foregroundStyle(Theme.amber)
                }

                Button {
                    model.logWeighIn(weightKg: weight, composition: composition)
                    dismiss()
                } label: {
                    Text("SAVE").font(.umbraWide(14)).tracking(1.4).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(composition.isValid ? Theme.accent : Theme.mist, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!composition.isValid)
                .accessibilityIdentifier("saveWeight")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .onAppear {
            weight = (model.profile.weightKg * 10).rounded() / 10
        }
    }

    /// The weight in tenths of a kilogram, so 75.3 never turns into 75.29999.
    private var inTenths: Int { Int((weight * 10).rounded()) }
    private var kilos: Binding<Int> {
        Binding(get: { min(150, max(40, inTenths / 10)) }, set: { weight = Double($0 * 10 + inTenths % 10) / 10 })
    }
    private var tenths: Binding<Int> {
        Binding(get: { inTenths % 10 }, set: { weight = Double(inTenths / 10 * 10 + $0) / 10 })
    }

    private func field(_ title: String, _ value: Binding<String>, _ last: Double?) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
            TextField("", text: value, prompt: Text(last.map { String(format: "%.1f", $0) } ?? "–").foregroundStyle(Theme.mist))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.umbraNumber(20))
                .foregroundStyle(Theme.paper)
                .frame(height: 46)
                .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .frame(maxWidth: .infinity)
    }

    /// Belgian keyboards type a comma.
    private func number(_ text: String) -> Double? { Double(text.replacingOccurrences(of: ",", with: ".")) }
}
