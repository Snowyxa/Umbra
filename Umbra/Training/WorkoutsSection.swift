import SwiftUI
import UmbraKit

/// Training → Workouts. Top to bottom: how hard today can be → log what you did → your week so far →
/// guided gym workouts → the few things you set up once.
struct WorkoutsSection: View {
    @Environment(AppModel.self) private var model
    @State private var sport: PlannedSession?
    @State private var logging: NewWorkout?
    @State private var editing: ActivityEditorView.Target?

    var body: some View {
        let day = model.trainingToday
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                VStack(alignment: .leading, spacing: 24) {
                    today(day)
                    // One at a time: the worst one first.
                    if let injury = model.injuriesToCheck.first { InjuryCheckIn(injury: injury) }
                }
                log
                WeekSection(week: model.trainedWeek) { editing = .existing($0) }
                gym
                setup
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $logging) { new in
            LogWorkoutSheet(kind: new.kind, minutes: model.suggestedMinutes(for: new.kind))
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
        .sheet(item: $sport) { session in
            SportSessionSheet(session: session, day: day)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
        .fullScreenCover(item: $editing) { target in
            ActivityEditorView(target: target) { editing = nil }
        }
    }

    private struct NewWorkout: Identifiable {
        let kind: ActivitySummary.Kind
        var id: String { kind.rawValue }
    }

    // MARK: Today

    private func today(_ day: TrainingDay) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(WeekPlan.name(day.weekday).uppercased())
                    .font(.umbraWide(12))
                    .tracking(1.6)
                    .foregroundStyle(Theme.mist)
                Spacer()
                Text(day.intensity.rawValue.uppercased())
                    .font(.umbraWide(10))
                    .tracking(1.4)
                    .foregroundStyle(day.intensity == .easy ? Theme.amber : Theme.paper.opacity(0.8))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.card, in: Capsule())
            }
            Text(day.headline)
                .font(.umbraWide(28))
                .foregroundStyle(Theme.paper)
                .accessibilityIdentifier("trainingHeadline")
            Text(day.advice)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .lineSpacing(3)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if let trend = model.hrvTrend {
                HRVTrendLine(trend: trend)
            }
            ForEach(day.sessions) { session in
                if let line = InjuryAdvice.sport(session.kind, injuries: model.activeInjuries) {
                    Label(line, systemImage: "cross.case")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !model.weekPlan.isEmpty { plannedRows(day) }
        }
    }

    private func plannedRows(_ day: TrainingDay) -> some View {
        VStack(spacing: 0) {
            if let warmUp = day.warmUp {
                NavigationLink(value: TrainingView.Route.routine(warmUp.id)) {
                    TrainingRow(symbol: "flame", title: "Warm up: \(warmUp.title)", detail: warmUp.lengthText, done: false)
                }
                RowDivider()
            }
            ForEach(day.sessions.filter { $0.kind != .rest }) { session in
                sessionRow(session)
                RowDivider()
            }
            if let coolDown = day.coolDown {
                NavigationLink(value: TrainingView.Route.routine(coolDown.id)) {
                    TrainingRow(symbol: "figure.cooldown", title: (day.sessions.allSatisfy { $0.kind == .rest } ? "" : "Stretch after: ") + coolDown.title,
                                detail: coolDown.lengthText, done: model.doneToday.contains { $0.title == coolDown.title })
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    @ViewBuilder
    private func sessionRow(_ session: PlannedSession) -> some View {
        let detail = session.workout?.subtitle ?? session.routine?.subtitle ?? "\(session.minutes) min"
        switch session.kind {
        case .gym:
            NavigationLink(value: TrainingView.Route.workout(session.workoutID ?? "full-athletic")) {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
            .accessibilityIdentifier("session-\(session.title)")
        case .mobility:
            NavigationLink(value: TrainingView.Route.routine(session.routineID ?? "full-body")) {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
        case .tennis, .volleyball:
            Button { sport = session } label: {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
            .accessibilityIdentifier("session-\(session.title)")
        case .rest:
            EmptyView()
        }
    }

    // MARK: Log a workout

    /// What you do most, one tap away. "Other" has every sport, and any start and end time.
    private var log: some View {
        VStack(alignment: .leading, spacing: 20) {
            TrainingTitle("LOG A WORKOUT")
            HStack(alignment: .top, spacing: 0) {
                ForEach(model.workoutShortcuts, id: \.self) { kind in
                    choice(ActivityLook.icon(kind), kind == .weightlifting ? "Gym" : kind.title, id: kind.rawValue) {
                        logging = NewWorkout(kind: kind)
                    }
                }
                choice("ellipsis", "Other", id: "other") { editing = .new(model.today) }
            }
        }
    }

    private func choice(_ symbol: String, _ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 25, weight: .light))
                    .foregroundStyle(Theme.accent)
                    .frame(height: 32)
                Text(title)
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(title)")
        .accessibilityIdentifier("log-\(id)")
    }

    // MARK: Gym

    private var gym: some View {
        VStack(alignment: .leading, spacing: 16) {
            TrainingTitle("GUIDED GYM WORKOUTS")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(TrainingLibrary.workouts) { workout in
                        NavigationLink(value: TrainingView.Route.workout(workout.id)) {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: workout.symbol)
                                    .font(.system(size: 24, weight: .light))
                                    .foregroundStyle(Theme.paper.opacity(0.85))
                                    .frame(height: 30)
                                Text(workout.title)
                                    .font(.umbraWide(13, .semibold))
                                    .foregroundStyle(Theme.paper)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(width: 112, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("workout-\(workout.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Set up once

    private var setup: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("YOUR SETUP")
            NavigationLink(value: TrainingView.Route.week) {
                TrainingRow(symbol: "calendar", title: "Usual week",
                            detail: model.weekPlan.isEmpty ? "Optional: Umbra then plans each day around it" : tomorrow, done: false)
            }
            .accessibilityIdentifier("usualWeek")
            RowDivider()
            NavigationLink(value: TrainingView.Route.setup) {
                TrainingRow(symbol: "slider.horizontal.3", title: "Made for you", detail: "Gym time, focus, mobile joints and your steps", done: false)
            }
            .accessibilityIdentifier("trainingSetup")
            RowDivider()
            NavigationLink(value: TrainingView.Route.exercises) {
                TrainingRow(symbol: "dumbbell", title: "All exercises", detail: "\(TrainingLibrary.movements.count) moves with how and why", done: false)
            }
            .accessibilityIdentifier("exerciseLibrary")
            if model.settings.shoeGuideEnabled {
                RowDivider()
                NavigationLink(value: TrainingView.Route.shoes) {
                    TrainingRow(symbol: "shoe", title: "Shoes", detail: "What to look for with your feet", done: false)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var tomorrow: String {
        let sessions = model.weekPlan.sessions(on: model.todayWeekday % 7 + 1)
        return "Tomorrow: " + (sessions.isEmpty ? "nothing planned" : sessions.map(\.title).joined(separator: " + "))
    }
}

// MARK: - This week

/// Seven bars, one per day: the longer you trained, the higher. Below it, what you did.
private struct WeekSection: View {
    let week: TrainedWeek
    let open: (ActivitySummary) -> Void
    @Environment(AppModel.self) private var model

    private static let barHeight: CGFloat = 72

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .firstTextBaseline) {
                TrainingTitle("THIS WEEK")
                Spacer()
                Text(week.text)
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .accessibilityIdentifier("weekTotal")
            }
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(1...7, id: \.self) { weekday in
                    let minutes = week.minutes(on: weekday)
                    let isToday = weekday == model.todayWeekday
                    VStack(spacing: 10) {
                        Capsule()
                            .fill(minutes > 0 ? Theme.accent : Theme.hairline)
                            .frame(width: 8, height: height(minutes))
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

            VStack(spacing: 0) {
                ForEach(week.workouts) { workout in
                    Button { open(workout) } label: {
                        TrainingRow(symbol: ActivityLook.icon(workout.kind), title: workout.kind.title, detail: detail(workout), done: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("logged-\(workout.kind.rawValue)")
                    if workout.id != week.workouts.last?.id { RowDivider() }
                }
            }
        }
    }

    /// A dot for a day without training. Two hours fills the bar, unless you trained longer than that.
    private func height(_ minutes: Int) -> CGFloat {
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

// MARK: - Logging one

/// How long, and when it ended. Umbra fills in heart rate and strain from the band.
private struct LogWorkoutSheet: View {
    let kind: ActivitySummary.Kind
    @State var minutes: Int
    @State private var end = Date()
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// The usual lengths, plus the one Umbra suggests.
    private let lengths: [Int]

    init(kind: ActivitySummary.Kind, minutes: Int) {
        self.kind = kind
        _minutes = State(initialValue: minutes)
        lengths = Set([30, 45, 60, 75, 90, 120, minutes]).sorted()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            HStack(spacing: 12) {
                Image(systemName: ActivityLook.icon(kind))
                    .font(.system(size: 24))
                    .foregroundStyle(Theme.accent)
                Text(kind.title)
                    .font(.umbraWide(22))
                    .foregroundStyle(Theme.paper)
            }
            VStack(alignment: .leading, spacing: 14) {
                TrainingTitle("HOW LONG")
                Chips(items: lengths, isOn: { $0 == minutes }, title: { TrainedWeek.length($0) }) { minutes = $0 }
            }
            HStack {
                Text("Finished at")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer()
                DatePicker("Finished at", selection: $end, in: ...Date())
                    .labelsHidden()
                    .colorScheme(Theme.colorScheme)
            }
            Spacer(minLength: 0)
            Button {
                model.logWorkout(kind, minutes: minutes, end: end)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                dismiss()
            } label: {
                Text("Save")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Theme.accent, in: Capsule())
            }
            .accessibilityIdentifier("saveWorkout")
        }
        .padding(24)
        .padding(.top, 8)
    }
}

// MARK: - Pieces

/// One quiet line: how this week's HRV compares with your normal.
private struct HRVTrendLine: View {
    let trend: HRVReadiness.Trend

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: trend == .above ? "arrow.up.right" : trend == .below ? "arrow.down.right" : "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(trend == .below ? Theme.amber : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.title)
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.paper)
                Text(trend.advice)
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hrvTrend")
    }
}

// MARK: - Tennis and volleyball

private struct SportSessionSheet: View {
    let session: PlannedSession
    let day: TrainingDay
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: session.kind.symbol)
                        .font(.system(size: 26))
                        .foregroundStyle(Theme.accent)
                    Text(session.title)
                        .font(.umbraWide(22))
                        .foregroundStyle(Theme.paper)
                }
                Text(session.kind == .tennis
                     ? "Warm up for 8 minutes first: it switches on the shoulder and hips. Stretch after, while you're still warm."
                     : "Warm up with easy jumps first, so the knees and ankles are ready. Stretch after, while you're still warm.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 0) {
                    if let warmUp = day.warmUp {
                        NavigationLink { RoutineDetailView(routine: warmUp).toolbar(.hidden, for: .navigationBar) } label: {
                            TrainingRow(symbol: "flame", title: warmUp.title, detail: warmUp.lengthText, done: false)
                        }
                        RowDivider()
                    }
                    if let coolDown = day.coolDown {
                        NavigationLink { RoutineDetailView(routine: coolDown).toolbar(.hidden, for: .navigationBar) } label: {
                            TrainingRow(symbol: "figure.cooldown", title: coolDown.title, detail: coolDown.lengthText, done: false)
                        }
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button {
                    model.markSportDone(session)
                    dismiss()
                } label: {
                    Text(model.isDone(session) ? "Done today" : "I played \(session.minutes) min")
                        .font(.umbraWide(15, .semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(model.isDone(session) ? Theme.mist : Theme.accent, in: Capsule())
                }
                .disabled(model.isDone(session))
                .accessibilityIdentifier("sportDone")
            }
            .padding(24)
            .background(Theme.card.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
