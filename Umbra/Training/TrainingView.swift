import SwiftUI
import UmbraKit

/// The Training tab. Big picture, top to bottom:
/// today (adjusted to recovery) → stretching (Bend-style routines and your streak) → your week → the library.
struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @State private var editingDay: Int?
    @State private var sport: PlannedSession?

    var body: some View {
        let day = model.trainingToday

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    Text("TRAINING")
                        .font(.umbraWide(14))
                        .tracking(1.6)
                        .foregroundStyle(Theme.paper)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)

                    today(day)
                    stretching
                    week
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

    private func today(_ day: TrainingDay) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(WeekPlan.name(day.weekday).uppercased())
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
            HStack(alignment: .firstTextBaseline) {
                Text(day.headline)
                    .font(.umbraWide(26))
                    .foregroundStyle(Theme.paper)
                    .accessibilityIdentifier("trainingHeadline")
                Spacer()
                Text(day.intensity.rawValue.uppercased())
                    .font(.umbraWide(11))
                    .tracking(1.4)
                    .foregroundStyle(day.intensity == .easy ? Theme.crimson : Theme.accent)
            }
            Text(day.advice)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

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
        VStack(alignment: .leading, spacing: 18) {
            TrainingTitle("STRETCHING")
            HStack(spacing: 0) {
                BigNumber(value: "\(model.stretchStreak)", label: "DAY STREAK", symbol: "flame.fill")
                Rectangle().fill(Theme.hairline).frame(width: 1, height: 44)
                BigNumber(value: "\(model.stretchConsistency)%", label: "LAST 2 WEEKS", symbol: "figure.flexibility")
            }
            ConsistencyDots(log: model.trainingLog, today: model.today, calendar: model.calendar)

            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 22) {
                    ForEach(StretchLibrary.browsable) { routine in
                        NavigationLink(value: Route.routine(routine.id)) {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: routine.symbol)
                                    .font(.system(size: 30, weight: .light))
                                    .foregroundStyle(Theme.accent)
                                    .frame(height: 40)
                                Text(routine.title)
                                    .font(.umbraWide(14, .semibold))
                                    .foregroundStyle(Theme.paper)
                                    .lineLimit(2)
                                Text(routine.lengthText)
                                    .font(.umbraWide(12, .medium))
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

    private var week: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("YOUR WEEK")
            ForEach(1...7, id: \.self) { weekday in
                let sessions = model.weekPlan.sessions(on: weekday)
                Button { editingDay = weekday } label: {
                    HStack(spacing: 14) {
                        Text(String(WeekPlan.name(weekday).prefix(3)).uppercased())
                            .font(.umbraWide(12))
                            .tracking(1.2)
                            .foregroundStyle(weekday == model.todayWeekday ? Theme.accent : Theme.mist)
                            .frame(width: 40, alignment: .leading)
                        HStack(spacing: 6) {
                            ForEach(sessions) { session in
                                Image(systemName: session.kind.symbol)
                                    .font(.system(size: 13))
                                    .foregroundStyle(session.kind == .rest ? Theme.mist : Theme.paper)
                            }
                        }
                        Text(sessions.isEmpty ? "Nothing planned" : sessions.map(\.title).joined(separator: " + "))
                            .font(.umbraWide(14, weekday == model.todayWeekday ? .semibold : .medium))
                            .foregroundStyle(sessions.isEmpty ? Theme.mist : Theme.paper)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mist.opacity(0.6))
                    }
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("weekday-\(weekday)")
                if weekday < 7 { RowDivider() }
            }
        }
    }

    // MARK: Library

    private var library: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrainingTitle("LIBRARY")
            NavigationLink(value: Route.exercises) {
                TrainingRow(symbol: "dumbbell", title: "Athletic exercises", detail: "\(TrainingLibrary.movements.count) moves for power, strength and injury-proofing", done: false)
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
        case workout(String), routine(String), exercises, stretches
    }

    private struct EditingDay: Identifiable {
        let weekday: Int
        var id: Int { weekday }
    }
}

// MARK: - Pieces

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
                .font(.system(size: 18))
                .foregroundStyle(done ? Theme.mist : Theme.accent)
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

private struct BigNumber: View {
    let value: String
    let label: String
    let symbol: String

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.accent)
                Text(value)
                    .font(.umbraNumber(30))
                    .foregroundStyle(Theme.paper)
            }
            Text(label)
                .font(.umbraWide(11))
                .tracking(1.4)
                .foregroundStyle(Theme.mist)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One dot per day for the last two weeks: filled when you stretched.
private struct ConsistencyDots: View {
    let log: TrainingLog
    let today: DayKey
    let calendar: Calendar

    var body: some View {
        let stretched = Set(log.entries.filter(\.isStretch).map { DayKey($0.date, calendar: calendar) })
        HStack(spacing: 0) {
            ForEach((0..<14).reversed(), id: \.self) { offset in
                let day = today.adding(days: -offset, calendar: calendar)
                Circle()
                    .fill(stretched.contains(day) ? Theme.accent : Theme.hairline)
                    .frame(width: 9, height: 9)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stretched on \(stretched.count) days")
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
