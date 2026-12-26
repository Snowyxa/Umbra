import Charts
import SwiftUI
import UmbraKit

/// Training → Weights and records: what you lifted today, how much every part of your body got this week, and your records.
struct StrengthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var adding = false
    /// Picked today, but no set yet.
    @State private var started: [String] = []

    var body: some View {
        let log = model.strengthLog
        let logged = log.lifts(on: model.today).map(\.liftID)
        let now = (logged + started.filter { !logged.contains($0) }).compactMap(LiftLibrary.lift)
        VStack(spacing: 0) {
            BackBar(title: "WEIGHTS") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 36) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .firstTextBaseline) {
                            title("Today")
                            Spacer()
                            if log.volume(on: model.today) > 0 {
                                Text("\(Int(log.volume(on: model.today))) kg moved")
                                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                            }
                        }
                        ForEach(now) { lift in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(lift.name).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                                SetEntry(lift: lift)
                            }
                            RowDivider()
                        }
                        Button { adding = true } label: {
                            Label("Add exercise", systemImage: "plus")
                                .font(.umbraWide(15, .semibold))
                                .foregroundStyle(now.isEmpty ? Theme.ink : Theme.accent)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(now.isEmpty ? Theme.accent : Theme.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("addLift")
                    }

                    if !log.entries.isEmpty {
                        VStack(alignment: .leading, spacing: 16) {
                            title("Sets, last 7 days")
                            ForEach(log.load(from: model.today.adding(days: -6, calendar: model.calendar), to: model.today)) { LoadBar(load: $0) }
                            Text("10 or more a week builds muscle well. Helping muscles count for half.")
                                .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        records(log)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(isPresented: $adding) {
            LiftPicker { lift in if !started.contains(lift.id) { started.append(lift.id) } }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).font(.umbraWide(17, .semibold)).foregroundStyle(Theme.paper)
    }

    @ViewBuilder
    private func records(_ log: StrengthLog) -> some View {
        let lifts = log.recentLifts.compactMap(LiftLibrary.lift).filter { log.best($0.id) != nil }
        if !lifts.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                title("Records").padding(.bottom, 6)
                ForEach(lifts) { lift in
                    if let best = log.best(lift.id) {
                        RecordRow(lift: lift, best: best, progress: log.progress(lift.id))
                        RowDivider()
                    }
                }
                Text("Max = the most you could probably lift once, worked out from your best set.")
                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
    }
}

/// The sets so far, and kilos and reps for the next one. Starts where you were last time.
struct SetEntry: View {
    let lift: Lift
    /// How long to rest after a set.
    var rest = 90
    var onSet: () -> Void = {}
    @Environment(AppModel.self) private var model
    @State private var next: StrengthLog.LiftSet?
    @State private var isRecord = false
    @State private var restUntil: Date?

    var body: some View {
        let sets = model.strengthLog.sets(of: lift.id, on: model.today)
        let set = next ?? model.strengthLog.suggestion(for: lift.id, on: model.today)
        VStack(alignment: .leading, spacing: 12) {
            if !sets.isEmpty {
                HStack(spacing: 10) {
                    Text(sets.map(\.text).joined(separator: "  ·  "))
                        .font(.umbraWide(14, .medium)).foregroundStyle(Theme.accent)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("sets-\(lift.id)")
                    Spacer(minLength: 0)
                    Button { withAnimation(.snappy) { model.strengthLog.removeLastSet(of: lift.id, on: model.today); isRecord = false } } label: {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.mist).frame(width: 36, height: 30)
                    }
                    .accessibilityLabel("Remove the last set")
                }
            } else if let last = model.strengthLog.previous(lift.id, before: model.today) {
                Text("Last time: " + last.sets.map(\.text).joined(separator: " · "))
                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                stepper(StrengthLog.weight(set.kg), "Weight", id: "kg-\(lift.id)",
                        down: { change(set) { $0.kg = max(0, $0.kg - 2.5) } }, up: { change(set) { $0.kg += 2.5 } })
                stepper("\(set.reps) reps", "Reps", id: "reps-\(lift.id)",
                        down: { change(set) { $0.reps = max(1, $0.reps - 1) } }, up: { change(set) { $0.reps += 1 } })
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    withAnimation(.snappy) { isRecord = model.strengthLog.add(set, of: lift.id, on: model.today) }
                    next = set
                    restUntil = Date().addingTimeInterval(Double(rest))
                    onSet()
                } label: {
                    Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.ink)
                        .frame(width: 52, height: 44).background(Theme.accent, in: Capsule())
                }
                .accessibilityLabel("Save this set")
                .accessibilityIdentifier("saveSet-\(lift.id)")
            }
            if isRecord {
                Label("New record", systemImage: "trophy").font(.umbraWide(13, .semibold)).foregroundStyle(Theme.amber)
            }
            if let restUntil { RestLine(until: restUntil) }
        }
        .buttonStyle(.plain)
    }

    private func change(_ set: StrengthLog.LiftSet, _ edit: (inout StrengthLog.LiftSet) -> Void) {
        var changed = set
        edit(&changed)
        next = changed
    }

    private func stepper(_ value: String, _ name: String, id: String, down: @escaping () -> Void, up: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Button(action: down) { Image(systemName: "minus").frame(width: 34, height: 44) }
                .buttonRepeatBehavior(.enabled)
                .accessibilityLabel("Less, \(name)")
                .accessibilityIdentifier("less-\(id)")
            Text(value).font(.umbraWide(14, .semibold)).foregroundStyle(Theme.paper)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier(id)
            Button(action: up) { Image(systemName: "plus").frame(width: 34, height: 44) }
                .buttonRepeatBehavior(.enabled)
                .accessibilityLabel("More, \(name)")
                .accessibilityIdentifier("more-\(id)")
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Theme.accent)
        .background(Theme.card, in: Capsule())
    }
}

/// Counts down your rest and then goes away.
private struct RestLine: View {
    let until: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: AppModel.isUITesting ? 3600 : 1)) { timeline in
            let left = Int(until.timeIntervalSince(timeline.date).rounded(.up))
            if left > 0 {
                Text("Rest \(left / 60):\(String(format: "%02d", left % 60))")
                    .font(.umbraNumber(15)).foregroundStyle(Theme.mist)
            }
        }
    }
}

private struct LoadBar: View {
    let load: StrengthLog.Load

    var body: some View {
        HStack(spacing: 12) {
            Text(load.part.title).font(.umbraWide(14, .medium)).foregroundStyle(Theme.paper).frame(width: 92, alignment: .leading)
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline)
                    if load.sets > 0 {
                        Capsule().fill(load.sets >= StrengthLog.goodSets ? Theme.connected : Theme.accent)
                            .frame(width: max(8, space.size.width * min(1, load.sets / StrengthLog.goodSets)))
                    }
                }
            }
            .frame(height: 8)
            Text(load.sets == load.sets.rounded() ? "\(Int(load.sets))" : String(format: "%.1f", load.sets))
                .font(.umbraNumber(15)).foregroundStyle(Theme.paper).frame(width: 40, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("load-\(load.part.rawValue)")
    }
}

/// Your best set; tap it for the line of how it grew.
private struct RecordRow: View {
    let lift: Lift
    let best: (set: StrengthLog.LiftSet, day: DayKey, oneRepMax: Double)
    let progress: [(day: DayKey, oneRepMax: Double)]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lift.name).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                        Text(best.set.text).font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    }
                    Spacer()
                    Text("max \(Int(best.oneRepMax.rounded())) kg").font(.umbraNumber(16)).foregroundStyle(Theme.accent)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("record-\(lift.id)")
            if open {
                if progress.count > 1 {
                    Chart(progress, id: \.day) { point in
                        LineMark(x: .value("Day", point.day.startDate(in: .current)), y: .value("kg", point.oneRepMax))
                        PointMark(x: .value("Day", point.day.startDate(in: .current)), y: .value("kg", point.oneRepMax))
                    }
                    .foregroundStyle(Theme.accent)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 120)
                } else {
                    Text("Your line starts after the second time.").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                }
            }
        }
        .padding(.vertical, 14)
    }
}

/// Pick an exercise: yours first, then by part of the body, with a search field.
private struct LiftPicker: View {
    let pick: (Lift) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var parts: [(title: String, lifts: [Lift])] {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty { return [("Found", LiftLibrary.search(search))] }
        let yours = model.strengthLog.recentLifts.prefix(8).compactMap(LiftLibrary.lift)
        return ([("Yours", yours)] + LiftLibrary.parts.map { part in (part.title, LiftLibrary.all.filter { $0.main == part && !yours.contains($0) }) })
            .filter { !$0.1.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.mist)
                TextField("Search", text: $search)
                    .font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("liftSearch")
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(Theme.cardRaised, in: Capsule())
            .padding(.top, 28)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(parts, id: \.title) { part in
                        Text(part.title).font(.umbraWide(13, .semibold)).foregroundStyle(Theme.mist).padding(.top, 18).padding(.bottom, 4)
                        ForEach(part.lifts) { lift in
                            Button { pick(lift); dismiss() } label: {
                                Text(lift.name).font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("lift-\(lift.id)")
                            RowDivider()
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Weekly goals

/// This week against your goals. Without goals it's one row, so it doesn't get in the way.
struct GoalsBlock: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false

    var body: some View {
        let progress = model.goalProgress
        Group {
            if progress.isEmpty {
                Button { editing = true } label: {
                    TrainingRow(symbol: "target", title: "Weekly goals", detail: "Optional: what do you want to reach every week?", done: false)
                }
            } else {
                Button { editing = true } label: {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("Weekly goals").font(.umbraWide(17, .semibold)).foregroundStyle(Theme.paper)
                            Spacer()
                            Chevron()
                        }
                        ForEach(progress) { goal in
                            VStack(spacing: 8) {
                                HStack {
                                    Text(goal.kind.title).foregroundStyle(Theme.paper)
                                    Spacer()
                                    Text(goal.text).foregroundStyle(goal.isReached ? Theme.connected : Theme.mist)
                                }
                                .font(.umbraWide(14, .medium))
                                ProgressView(value: goal.fraction).tint(goal.isReached ? Theme.connected : Theme.accent)
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("goal-\(goal.kind.rawValue)")
                        }
                    }
                    .contentShape(Rectangle())
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weeklyGoals")
        .sheet(isPresented: $editing) {
            GoalsEditor()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
    }
}

private struct GoalsEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Weekly goals").font(.umbraWide(18, .semibold)).foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }.font(.umbraWide(16, .semibold)).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("goalsDone")
            }
            Text("Monday to Sunday. Umbra counts by itself.").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(WeeklyGoals.Kind.allCases) { kind in
                        ToggleRow(title: kind.title, isOn: Binding(
                            get: { model.weeklyGoals[kind] != nil },
                            set: { on in withAnimation(.snappy) { model.weeklyGoals[kind] = on ? kind.start : nil } }), id: "goalToggle-\(kind.rawValue)")
                        if let target = model.weeklyGoals[kind] {
                            MenuRow(title: "Every week", value: kind.text(target), id: "goalTarget-\(kind.rawValue)") {
                                ForEach(kind.options, id: \.self) { amount in
                                    Button(kind.text(amount)) { model.weeklyGoals[kind] = amount }
                                }
                            }
                        }
                        RowDivider()
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
    }
}
