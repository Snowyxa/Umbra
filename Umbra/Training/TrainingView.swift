import SwiftUI
import UmbraKit

/// The Training tab. Big picture, top to bottom:
/// today (adjusted to recovery and injuries) → the Bend-O-Meter and stretching → your week → your body → the library.
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @State private var editingDay: Int?
    @State private var sport: PlannedSession?

    var body: some View {
        let day = model.trainingToday

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    Text("TRAINING")
                        .font(.umbraWide(14))
                        .tracking(1.6)
                        .foregroundStyle(Theme.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)

                    today(day)
                    stretching
                    week
                    yourBody
                    library
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                Group {
                    switch route {
                    case .workout(let id):
                        if let workout = TrainingLibrary.workout(id) { WorkoutView(workout: workout, day: model.trainingToday) }
                    case .routine(let id):
                        if let routine = StretchLibrary.routine(id) { RoutineDetailView(routine: routine) }
                    case .exercises:
                        MovementLibraryView()
                    case .stretches:
                        StretchLibraryView()
                    case .daily:
                        RoutineDetailView(routine: model.dailyBend)
                    case .injuries:
                        InjuryLogView()
                    case .setup:
                        TrainingSetupView()
                    case .shoes:
                        ShoeGuideView()
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .sheet(item: Binding(get: { editingDay.map(EditingDay.init) }, set: { editingDay = $0?.weekday })) { editing in
            DayEditorSheet(weekday: editing.weekday)
                .presentationDetents([.medium, .large])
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
    }

    // MARK: Today

    @ViewBuilder
    private func today(_ day: TrainingDay) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            if model.weekPlan.isEmpty {
                emptyWeek
            } else {
                plannedToday(day)
            }
            // One at a time: the worst one first.
            if let injury = model.injuriesToCheck.first { InjuryCheckIn(injury: injury) }
        }
    }

    /// Nothing planned yet: one quiet invitation instead of a pre-filled week.
    private var emptyWeek: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(WeekPlan.name(model.todayWeekday).uppercased())
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
            Text("Plan your week")
                .font(.umbraWide(28))
                .foregroundStyle(Theme.paper)
                .accessibilityIdentifier("trainingHeadline")
            Text("Tap a day below to add gym, tennis, volleyball or stretching. Umbra adjusts each day to your recovery.")
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                withAnimation(.snappy) { model.weekPlan = .starter }
            } label: {
                Text("Start from a suggestion")
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 4)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("useSuggestedWeek")
        }
    }

    private func plannedToday(_ day: TrainingDay) -> some View {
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

            VStack(spacing: 0) {
                if let warmUp = day.warmUp {
                    NavigationLink(value: Route.routine(warmUp.id)) {
                        TrainingRow(symbol: "flame", title: "Warm up: \(warmUp.title)", detail: warmUp.lengthText, done: false)
                    }
                    RowDivider()
                }
                ForEach(day.sessions.filter { $0.kind != .rest }) { session in
                    sessionRow(session)
                    RowDivider()
                }
                if let coolDown = day.coolDown {
                    NavigationLink(value: Route.routine(coolDown.id)) {
                        TrainingRow(symbol: "figure.cooldown", title: (day.sessions.allSatisfy { $0.kind == .rest } ? "" : "Stretch after: ") + coolDown.title,
                                    detail: coolDown.lengthText, done: model.doneToday.contains { $0.title == coolDown.title })
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
    }

    @ViewBuilder
    private func sessionRow(_ session: PlannedSession) -> some View {
        let detail = session.workout?.subtitle ?? session.routine?.subtitle ?? "\(session.minutes) min"
        switch session.kind {
        case .gym:
            NavigationLink(value: Route.workout(session.workoutID ?? "full-athletic")) {
                TrainingRow(symbol: session.kind.symbol, title: session.title, detail: detail, done: model.isDone(session))
            }
            .accessibilityIdentifier("session-\(session.title)")
        case .mobility:
            NavigationLink(value: Route.routine(session.routineID ?? "full-body")) {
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

    // MARK: Stretching

    private var stretching: some View {
        VStack(alignment: .leading, spacing: 16) {
            let bend = model.bend
            TrainingTitle("BEND-O-METER")
            BendMeterView(reading: bend, streak: model.stretchStreak)
                .padding(.vertical, 8)
            NavigationLink(value: Route.daily) {
                TrainingRow(symbol: "figure.flexibility", title: bend.stretchedToday ? "Stretched today" : "Daily bend",
                            detail: "\(model.dailyBend.subtitle) · \(model.dailyBend.lengthText)", done: bend.stretchedToday)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dailyBend")

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(StretchLibrary.browsable) { routine in
                        NavigationLink(value: Route.routine(routine.id)) {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: routine.symbol)
                                    .font(.system(size: 24, weight: .light))
                                    .foregroundStyle(Theme.paper.opacity(0.85))
                                    .frame(height: 30)
                                Text(routine.title)
                                    .font(.umbraWide(13, .semibold))
                                    .foregroundStyle(Theme.paper)
                                    .lineLimit(2)
                                Text(routine.lengthText)
                                    .font(.umbraWide(11, .medium))
                                    .foregroundStyle(Theme.mist)
                            }
                            .frame(width: 104, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("routine-\(routine.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: Week

    /// The week as one calm strip: a letter and a soft dot per day. Tap a day to plan it.
    private var week: some View {
        VStack(alignment: .leading, spacing: 16) {
            TrainingTitle("YOUR WEEK")
            HStack(spacing: 0) {
                ForEach(1...7, id: \.self) { weekday in
                    let sessions = model.weekPlan.sessions(on: weekday)
                    let isToday = weekday == model.todayWeekday
                    Button { editingDay = weekday } label: {
                        VStack(spacing: 10) {
                            Text(String(WeekPlan.name(weekday).prefix(1)))
                                .font(.umbraWide(12, isToday ? .bold : .medium))
                                .foregroundStyle(isToday ? Theme.paper : Theme.mist)
                            ZStack {
                                Circle()
                                    .fill(sessions.isEmpty ? Color.clear : Theme.card)
                                Circle()
                                    .strokeBorder(isToday ? Theme.accent.opacity(0.8) : (sessions.isEmpty ? Theme.hairline : Color.clear),
                                                  style: StrokeStyle(lineWidth: 1, dash: sessions.isEmpty && !isToday ? [2, 3] : []))
                                if let first = sessions.first {
                                    Image(systemName: first.kind.symbol)
                                        .font(.system(size: 14))
                                        .foregroundStyle(first.kind == .rest ? Theme.mist : Theme.paper)
                                } else {
                                    Image(systemName: "plus")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Theme.mist.opacity(0.5))
                                }
                            }
                            .frame(width: 40, height: 40)
                            .overlay(alignment: .topTrailing) {
                                if sessions.count > 1 {
                                    Text("\(sessions.count)")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                        .frame(width: 15, height: 15)
                                        .background(Theme.paper, in: Circle())
                                        .offset(x: 3, y: -3)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(WeekPlan.name(weekday)): \(sessions.isEmpty ? "nothing planned" : sessions.map(\.title).joined(separator: " and "))")
                    .accessibilityIdentifier("weekday-\(weekday)")
                }
            }
            if !model.weekPlan.isEmpty {
                let tomorrow = model.weekPlan.sessions(on: model.todayWeekday % 7 + 1)
                Text("Tomorrow: " + (tomorrow.isEmpty ? "nothing planned" : tomorrow.map(\.title).joined(separator: " + ")))
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
            }
        }
    }

    // MARK: Your body

    private var yourBody: some View {
        let injuries = model.activeInjuries
        return VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("YOUR BODY")
            NavigationLink(value: Route.injuries) {
                TrainingRow(symbol: "cross.case", title: "Injuries",
                            detail: injuries.isEmpty ? "Something hurts? Tap where" : injuries.map { "\($0.title) \($0.pain)/10" }.joined(separator: " · "), done: false)
            }
            .accessibilityIdentifier("injuryLog")
            RowDivider()
            NavigationLink(value: Route.setup) {
                TrainingRow(symbol: "slider.horizontal.3", title: "Made for you", detail: "Gym time, focus, mobile joints and your steps", done: false)
            }
            .accessibilityIdentifier("trainingSetup")
            if model.settings.shoeGuideEnabled {
                RowDivider()
                NavigationLink(value: Route.shoes) {
                    TrainingRow(symbol: "shoe", title: "Shoes", detail: "What to look for with your feet", done: false)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: Library

    private var library: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("LIBRARY")
            NavigationLink(value: Route.exercises) {
                TrainingRow(symbol: "dumbbell", title: "Athletic exercises", detail: "\(TrainingLibrary.movements.count) moves for power, strength, core and tendons", done: false)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("exerciseLibrary")
            RowDivider()
            NavigationLink(value: Route.stretches) {
                TrainingRow(symbol: "figure.flexibility", title: "All stretches", detail: "\(StretchLibrary.all.count) stretches with how-to and cautions", done: false)
            }
            .buttonStyle(.plain)
        }
    }

    enum Route: Hashable {
        case workout(String), routine(String), exercises, stretches, daily, injuries, setup, shoes
    }

    private struct EditingDay: Identifiable {
        let weekday: Int
        var id: Int { weekday }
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

struct TrainingTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.umbraWide(12))
            .tracking(1.6)
            .foregroundStyle(Theme.mist)
    }
}

struct TrainingRow: View {
    let symbol: String
    let title: String
    let detail: String
    let done: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(done ? Theme.mist : Theme.paper.opacity(0.85))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(done ? Theme.mist : Theme.paper)
                    .strikethrough(done, color: Theme.mist)
                Text(detail)
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Image(systemName: done ? "checkmark" : "chevron.right")
                .font(.system(size: done ? 14 : 11, weight: .semibold))
                .foregroundStyle(done ? Theme.connected : Theme.mist.opacity(0.6))
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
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

// MARK: - Editing a day of the week

private struct DayEditorSheet: View {
    let weekday: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        let sessions = model.weekPlan.sessions(on: weekday)
        VStack(alignment: .leading, spacing: 18) {
            Text(WeekPlan.name(weekday))
                .font(.umbraWide(22))
                .foregroundStyle(Theme.paper)
                .padding(.top, 8)

            VStack(spacing: 0) {
                if sessions.isEmpty {
                    Text("Nothing planned.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                }
                ForEach(sessions) { session in
                    HStack(spacing: 14) {
                        Image(systemName: session.kind.symbol)
                            .font(.system(size: 17))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.title)
                                .font(.umbraWide(15, .semibold))
                                .foregroundStyle(Theme.paper)
                            if session.kind != .rest {
                                Text("\(session.minutes) min")
                                    .font(.umbraWide(13, .medium))
                                    .foregroundStyle(Theme.mist)
                            }
                        }
                        Spacer()
                        Button {
                            withAnimation(.snappy) { model.removeSession(session.id, on: weekday) }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.mist)
                                .frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Remove \(session.title)")
                    }
                    .padding(.vertical, 10)
                    RowDivider()
                }
            }

            Menu {
                Menu("Gym") {
                    ForEach(TrainingLibrary.workouts) { workout in
                        Button(workout.title) { add(PlannedSession(kind: .gym, workoutID: workout.id)) }
                    }
                }
                Menu("Tennis") {
                    ForEach([60, 90, 120, 150], id: \.self) { minutes in
                        Button("\(minutes) min") { add(PlannedSession(kind: .tennis, minutes: minutes)) }
                    }
                }
                Menu("Volleyball") {
                    ForEach([60, 90, 120], id: \.self) { minutes in
                        Button("\(minutes) min") { add(PlannedSession(kind: .volleyball, minutes: minutes)) }
                    }
                }
                Menu("Stretch & mobility") {
                    ForEach(StretchLibrary.browsable) { routine in
                        Button("\(routine.title) · \(routine.lengthText)") { add(PlannedSession(kind: .mobility, routineID: routine.id)) }
                    }
                }
                Button("Rest day") { add(PlannedSession(kind: .rest)) }
            } label: {
                Label("Add to \(WeekPlan.name(weekday))", systemImage: "plus")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityIdentifier("addSession")
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    private func add(_ session: PlannedSession) {
        withAnimation(.snappy) { model.addSession(session, on: weekday) }
    }
}
