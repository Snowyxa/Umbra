import SwiftUI
import UmbraKit

/// A gym day, one step at a time: the picture, your sets, and Next. The first set starts the session.
/// Closing it keeps the session: Training shows Continue.
struct GymPlayerView: View {
    /// nil: something else than your usual days, so the list starts empty.
    let focus: GymFocus?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// The exercise on screen. It stays there when the list around it changes.
    @State private var current: String?
    /// Where that was, for when it's taken out.
    @State private var place = 0
    @State private var opened = Date()
    @State private var restUntil: Date?
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case list, pick(LiftChange), guide(Lift)
        var id: String {
            switch self {
            case .list: return "list"
            case .pick(let change): return change.id
            case .guide(let lift): return "guide-\(lift.id)"
            }
        }
    }

    var body: some View {
        let plan = model.gymPlan(for: focus)
        let index = self.index(in: plan)
        VStack(spacing: 0) {
            header(plan, index)
            if plan.steps.indices.contains(index) {
                progress(plan, index)
                step(plan.steps[index], in: plan)
                controls(plan, index)
            } else {
                empty
            }
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear {
            guard current == nil, model.activeGym?.focus == focus, model.activeGym != nil else { return }
            show(plan.current(in: model.strengthLog, on: model.today), in: plan)
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .list:
                    GymListView(focus: focus, open: { lift in current = lift }, finish: model.activeGym == nil ? nil : finish)
                case .pick(let change):
                    LiftPicker(title: change.title, first: change.part) { lift in
                        place = self.index(in: model.gymPlan(for: focus))
                        withAnimation(.snappy) { model.changeGymPlan(for: focus) { change.apply(lift.id, to: &$0) } }
                        if case .combine = change { return }
                        current = lift.id
                    }
                case .guide(let lift):
                    LiftGuide(lift: lift)
                }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.card)
        }
    }

    private func index(in plan: GymPlan) -> Int {
        current.flatMap(plan.index(of:)) ?? min(place, max(0, plan.steps.count - 1))
    }

    private func show(_ index: Int, in plan: GymPlan) {
        guard plan.steps.indices.contains(index) else { return }
        place = index
        current = plan.steps[index].lifts.first
    }

    private func finish() {
        model.finishGym()
        dismiss()
    }

    // MARK: Pieces

    private func header(_ plan: GymPlan, _ index: Int) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close")
            .accessibilityIdentifier("closeGym")
            Spacer()
            Text(plan.steps.isEmpty ? "GYM" : "\(index + 1) OF \(plan.steps.count)")
                .font(.umbraWide(14)).tracking(1.6).foregroundStyle(Theme.paper)
                .accessibilityIdentifier("gymStep")
            Spacer()
            Button { sheet = .list } label: {
                Image(systemName: "list.bullet").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
            }
            .accessibilityLabel("All exercises")
            .accessibilityIdentifier("gymList")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    /// One piece per step: blue when you did a set of it.
    private func progress(_ plan: GymPlan, _ index: Int) -> some View {
        let done = Set(model.strengthLog.lifts(on: model.today).map(\.liftID))
        return HStack(spacing: 5) {
            ForEach(Array(plan.steps.enumerated()), id: \.element.id) { position, step in
                Capsule()
                    .fill(step.lifts.contains(where: done.contains) ? Theme.accent : position == index ? Theme.paper : Theme.hairline)
                    .frame(height: position == index ? 5 : 3)
            }
        }
        .frame(height: 5)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .accessibilityHidden(true)
    }

    private func step(_ step: GymStep, in plan: GymPlan) -> some View {
        let lifts = step.lifts.compactMap(LiftLibrary.lift)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 8) {
                    ForEach(lifts) { lift in picture(lift).frame(maxWidth: .infinity) }
                }
                .frame(height: step.isCombined ? 180 : 270)
                if step.isCombined {
                    Text("One set of each, then rest.")
                        .font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                }
                ForEach(lifts) { lift in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top, spacing: 6) {
                            LiftHeader(lift: lift)
                            LiftMenu(lift: lift, step: step, plan: plan) { sheet = .pick($0) } change: { change in
                                place = index(in: plan)
                                withAnimation(.snappy) { model.changeGymPlan(for: focus, change) }
                            }
                        }
                        SetEntry(lift: lift) {
                            model.savedSet(for: focus, opened: opened)
                            restUntil = plan.restsAfter(lift.id) ? Date().addingTimeInterval(90) : nil
                        }
                    }
                    if lift != lifts.last { RowDivider() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        // A new step starts at the top, with its own weights.
        .id(step.id)
    }

    /// Still, so the page is calm. Tap it to see it move, or to read how it goes.
    @ViewBuilder
    private func picture(_ lift: Lift) -> some View {
        if ExerciseArt.hasGuide(lift.id) {
            Button { sheet = .guide(lift) } label: {
                FigureView(lift)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: ExerciseArt.drawing(lift.id) == nil ? "info" : "play.fill")
                            .font(.system(size: 14)).foregroundStyle(Theme.accent)
                            .frame(width: 40, height: 40).background(Theme.cardRaised, in: Circle())
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("See how \(lift.name) goes")
            .accessibilityIdentifier("show-\(lift.id)")
        } else {
            FigureView(lift)
        }
    }

    private func controls(_ plan: GymPlan, _ index: Int) -> some View {
        let isLast = index == plan.steps.count - 1
        return VStack(spacing: 10) {
            if let restUntil { RestLine(until: restUntil) }
            HStack(spacing: 12) {
                if index > 0 {
                    Button { withAnimation(.snappy) { show(index - 1, in: plan) } } label: {
                        Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.paper)
                            .frame(width: 54, height: 54).background(Theme.cardRaised, in: Circle())
                    }
                    .accessibilityLabel("Previous exercise")
                    .accessibilityIdentifier("previousLift")
                }
                if !isLast {
                    main("Next", id: "nextLift") { withAnimation(.snappy) { show(index + 1, in: plan) } }
                } else if model.activeGym != nil {
                    main("Finish", id: "finishGym", action: finish)
                } else {
                    // Nothing saved yet, so there's nothing to finish.
                    main("Close", id: "leaveGym") { dismiss() }
                }
            }
            if !isLast {
                Text("Then: \(plan.steps[index + 1].title)")
                    .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var empty: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("What do you want to start with?")
                .font(.umbraWide(20)).foregroundStyle(Theme.paper).multilineTextAlignment(.center)
            main("Add exercise", id: "addFirstLift") { sheet = .pick(.add) }
            // Everything was taken out after a set: the session can still be saved.
            if model.activeGym != nil {
                Button("Finish", action: finish)
                    .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("finishGym")
            }
            Spacer()
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private func main(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.umbraWide(16, .semibold)).foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(Theme.accent, in: Capsule())
        }
        .accessibilityIdentifier(id)
    }
}

/// How an exercise goes: the drawing moves between its poses, with one short text.
private struct LiftGuide: View {
    let lift: Lift
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text(lift.name).font(.umbraWide(20)).foregroundStyle(Theme.paper)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("closeGuide")
                }
                FigureView(lift, moves: true)
                    .frame(maxWidth: .infinity)
                    .frame(height: 300)
                if let how = ExerciseArt.how(lift.id) { HowLine(label: "HOW", text: how) }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }
}
