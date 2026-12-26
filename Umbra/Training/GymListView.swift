import SwiftUI
import UmbraKit

/// What the next exercise you pick is for.
enum LiftChange: Identifiable {
    case add, swap(Lift), combine(Lift)

    var id: String {
        switch self {
        case .add: return "add"
        case .swap(let lift): return "swap-\(lift.id)"
        case .combine(let lift): return "combine-\(lift.id)"
        }
    }

    var title: String {
        switch self {
        case .add: return "Add exercise"
        case .swap(let lift): return "Swap \(lift.name)"
        case .combine(let lift): return "Combine \(lift.name) with"
        }
    }

    /// The part of the body to show first.
    var part: GymFocus? {
        switch self {
        case .add: return nil
        case .swap(let lift), .combine(let lift): return lift.main
        }
    }

    func apply(_ picked: String, to plan: inout GymPlan) {
        switch self {
        case .add: plan.add(picked)
        case .swap(let lift): plan.swap(lift.id, for: picked)
        case .combine(let lift): plan.combine(lift.id, with: picked)
        }
    }
}

/// The three dots next to an exercise: swap it, combine it, or take it out.
struct LiftMenu: View {
    let lift: Lift
    let step: GymStep
    let plan: GymPlan
    let pick: (LiftChange) -> Void
    let change: ((inout GymPlan) -> Void) -> Void

    var body: some View {
        Menu {
            Button { pick(.swap(lift)) } label: { Label("Swap", systemImage: "arrow.triangle.2.circlepath") }
            if plan.canCombine(lift.id) {
                Button { pick(.combine(lift)) } label: { Label("Combine with another", systemImage: "link") }
            }
            if step.isCombined {
                Button { change { $0.split(step) } } label: { Label("Do them separately", systemImage: "rectangle.split.1x2") }
            }
            Button(role: .destructive) { change { $0.remove(lift.id) } } label: { Label("Remove", systemImage: "minus.circle") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.accent)
                .frame(width: 44, height: 30)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Change \(lift.name)")
        .accessibilityIdentifier("change-\(lift.id)")
    }
}

/// All exercises of a gym day: take out, add, combine, or drag them in your order. Umbra keeps it for next time.
struct GymListView: View {
    let focus: GymFocus?
    /// During a workout: a tap goes to that exercise.
    var open: ((String) -> Void)?
    /// During a workout with sets.
    var finish: (() -> Void)?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var picking: LiftChange?

    var body: some View {
        let plan = model.gymPlan(for: focus)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Your exercises").font(.umbraWide(20)).foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("closeGymList")
            }
            .padding(.top, 28)
            if plan.steps.count > 1 {
                Text("Hold and drag to change the order.")
                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                    .padding(.top, 6)
            }
            List {
                ForEach(plan.steps) { step in row(step, in: plan) }
                    .onMove { from, to in change { $0.move(from: from, to: to) } }
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(Theme.hairline)
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                VStack(spacing: 14) {
                    button("Add exercise", id: "addLift", filled: finish == nil) { picking = .add }
                    if let finish { button("Finish workout", id: "finishFromList", filled: true) { dismiss(); finish() } }
                    if let focus, model.gymPlans.isYours(focus) {
                        Button("Back to Umbra's list") { withAnimation(.snappy) { model.gymPlans.reset(focus) } }
                            .font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                            .accessibilityIdentifier("resetGym")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 14)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets())
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.hidden)
            .padding(.top, 8)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .sheet(item: $picking) { picked in
            LiftPicker(title: picked.title, first: picked.part) { lift in change { picked.apply(lift.id, to: &$0) } }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
    }

    private func change(_ change: (inout GymPlan) -> Void) {
        withAnimation(.snappy) { model.changeGymPlan(for: focus, change) }
    }

    /// Combined exercises share a row, with a line along them.
    private func row(_ step: GymStep, in plan: GymPlan) -> some View {
        HStack(spacing: 10) {
            if step.isCombined { Capsule().fill(Theme.accent).frame(width: 3) }
            VStack(spacing: 10) {
                ForEach(step.lifts.compactMap(LiftLibrary.lift)) { lift in
                    HStack(spacing: 10) {
                        Button { change { $0.remove(lift.id) } } label: {
                            Image(systemName: "minus.circle").font(.system(size: 20)).foregroundStyle(Theme.crimson)
                                .frame(width: 36, height: 44).contentShape(Rectangle())
                        }
                        .accessibilityLabel("Remove \(lift.name)")
                        .accessibilityIdentifier("remove-\(lift.id)")
                        if let open {
                            Button { open(lift.id); dismiss() } label: { name(lift) }
                                .accessibilityIdentifier("step-\(lift.id)")
                        } else {
                            name(lift)
                        }
                        LiftMenu(lift: lift, step: step, plan: plan) { picking = $0 } change: { change($0) }
                    }
                }
            }
        }
        // Without this the row takes one tap for all its buttons together.
        .buttonStyle(.borderless)
    }

    private func name(_ lift: Lift) -> some View {
        let sets = model.strengthLog.sets(of: lift.id, on: model.today).count
        return HStack(spacing: 12) {
            FigureView(lift).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(lift.name).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper).multilineTextAlignment(.leading)
                if sets > 0 {
                    Text(sets == 1 ? "1 set done" : "\(sets) sets done").font(.umbraWide(12, .medium)).foregroundStyle(Theme.accent)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private func button(_ title: String, id: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.umbraWide(15, .semibold)).foregroundStyle(filled ? Theme.ink : Theme.accent)
                .frame(maxWidth: .infinity).frame(height: 50)
                .background(filled ? Theme.accent : Theme.cardRaised, in: Capsule())
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier(id)
    }
}
