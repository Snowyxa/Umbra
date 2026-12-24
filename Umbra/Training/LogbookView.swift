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
                            TrainingRow(symbol: ActivityLook.icon(workout.kind), title: workout.kind.logTitle, detail: detail(workout), done: false)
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
                .accessibilityLabel("\(WeekPlan.name(weekday)): \(minutes > 0 ? TrainedWeek.length(minutes) : "nothing logged")")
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
        if workout.averageHeartRate > 0 { parts.append("strain \(Format.oneDecimal(workout.strain))") }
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

// MARK: - Logging one

/// One page: what, how long, when it ended. It opens on what you do most, with your usual length, so often you only
/// tap Save. Umbra fills in heart rate and strain from the band.
struct LogWorkoutSheet: View {
    let kinds: [ActivitySummary.Kind]
    @State private var kind: ActivitySummary.Kind = .weightlifting
    @State private var minutes = 60
    @State private var pickedLength = false
    @State private var showsAll = false
    @State private var end = Date()
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// The usual lengths, plus the one Umbra suggests.
    private var lengths: [Int] { Set([30, 45, 60, 90, 120, minutes, model.suggestedMinutes(for: kind)]).sorted() }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    VStack(alignment: .leading, spacing: 14) {
                        question("What did you do?")
                        Chips(items: showsAll ? kinds : Array(kinds.prefix(4)), isOn: { $0 == kind }, title: \.logTitle) { choose($0) }
                        if !showsAll {
                            Button("More sports") { withAnimation(.snappy) { showsAll = true } }
                                .font(.umbraWide(14, .semibold))
                                .foregroundStyle(Theme.accent)
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("moreSports")
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        question("How long?")
                        Chips(items: lengths, isOn: { $0 == minutes }, title: { TrainedWeek.length($0) }) {
                            minutes = $0
                            pickedLength = true
                        }
                    }
                    HStack {
                        question("Finished at")
                        Spacer()
                        DatePicker("Finished at", selection: $end, in: ...Date())
                            .labelsHidden()
                            .colorScheme(Theme.colorScheme)
                    }
                }
                .padding(.top, 34)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            Button {
                model.logWorkout(kind, minutes: minutes, end: end)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            } label: {
                Text("Save")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.accent, in: Capsule())
            }
            .accessibilityIdentifier("saveWorkout")
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .onAppear { choose(kinds.first ?? .weightlifting) }
    }

    private func question(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(16, .semibold))
            .foregroundStyle(Theme.paper)
    }

    /// A length you picked yourself stays when you change the sport.
    private func choose(_ new: ActivitySummary.Kind) {
        kind = new
        if !pickedLength { minutes = model.suggestedMinutes(for: new) }
    }
}
