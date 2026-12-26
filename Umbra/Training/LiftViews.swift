import Charts
import SwiftUI
import UmbraKit

/// The name and your record. Tap it for the line of how you grew.
struct LiftHeader: View {
    let lift: Lift
    @Environment(AppModel.self) private var model
    @State private var open = false

    var body: some View {
        let best = model.strengthLog.best(lift.id)
        VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { open.toggle() } } label: {
                HStack(alignment: .firstTextBaseline) {
                    Text(lift.name).font(.umbraWide(16, .semibold)).foregroundStyle(Theme.paper)
                    Spacer()
                    if let best {
                        Label(best.set.text, systemImage: "trophy")
                            .font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
                            .accessibilityLabel("Your record: \(best.set.text)")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(best == nil)
            .accessibilityIdentifier("record-\(lift.id)")
            if open, let best {
                let progress = model.strengthLog.progress(lift.id)
                Text("You could probably lift \(Int(best.oneRepMax.rounded())) kg once.")
                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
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
    }
}

/// The sets so far, and kilos and reps for the next one. Starts where you were last time.
struct SetEntry: View {
    let lift: Lift
    /// How long to rest after a set. nil: the page shows the rest itself.
    var rest: Int?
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
                    if let rest { restUntil = Date().addingTimeInterval(Double(rest)) }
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
struct RestLine: View {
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

/// Pick an exercise: yours first, then by part of the body, with a search field.
struct LiftPicker: View {
    let title: String
    /// This part of the body comes first: what you swap is mostly for the same muscles.
    var first: GymFocus?
    let pick: (Lift) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var parts: [(title: String, lifts: [Lift])] {
        if !search.trimmingCharacters(in: .whitespaces).isEmpty { return [("Found", LiftLibrary.search(search))] }
        let yours = model.strengthLog.recentLifts.prefix(8).compactMap(LiftLibrary.lift)
        let order = LiftLibrary.parts.filter { $0 == first } + LiftLibrary.parts.filter { $0 != first }
        return ([("Yours", yours)] + order.map { part in (part.title, LiftLibrary.all.filter { $0.main == part && !yours.contains($0) }) })
            .filter { !$0.1.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.umbraWide(20)).foregroundStyle(Theme.paper)
                .padding(.top, 28)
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
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(parts, id: \.title) { part in
                        Text(part.title).font(.umbraWide(13, .semibold)).foregroundStyle(Theme.mist).padding(.top, 18).padding(.bottom, 4)
                        ForEach(part.lifts) { lift in
                            Button { pick(lift); dismiss() } label: {
                                HStack(spacing: 14) {
                                    FigureView(lift).frame(width: 48, height: 48)
                                    Text(lift.name).font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 6)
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
