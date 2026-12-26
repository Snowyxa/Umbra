import SwiftUI
import UmbraKit

/// The top of Workouts: the gym day you did longest ago, one button to start it, and your other days under it,
/// with the ready-made workouts you added. The plus adds more.
struct NextUpBlock: View {
    @Environment(AppModel.self) private var model
    @State private var picked: Pick?
    @State private var adding = false
    /// "Pick my own" was tapped in the list: open it once the list is gone.
    @State private var wantsOwn = false
    @State private var playing: GymPage?
    @State private var changing: GymPage?

    /// The small button you tapped.
    private enum Pick: Equatable {
        case day(GymFocus), workout(String)
    }

    /// A gym day to open. No focus: something else than your usual days.
    private struct GymPage: Identifiable {
        let focus: GymFocus?
        var id: String { focus?.rawValue ?? "other" }
    }

    var body: some View {
        let days = model.gymRotation.days
        let pinned = TrainingLibrary.pinned(model.settings.pinnedWorkouts)
        let workout = pinned.first { picked == .workout($0.id) }
        let going = model.activeGym
        // The one you tapped, else the session you're in, else the next one. A session of something else has no day.
        var pickedDay: GymFocus?
        if case .day(let focus)? = picked { pickedDay = focus }
        let day = workout != nil ? nil : days.first { $0.focus == (pickedDay ?? going?.focus) } ?? (pickedDay == nil && going != nil ? nil : days.first)
        return VStack(spacing: 0) {
            if let workout {
                ready(workout)
            } else {
                gymDay(day, days: days)
            }
            pills(days: days, pinned: pinned, day: day, workout: workout)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .fullScreenCover(item: $playing) { GymPlayerView(focus: $0.focus) }
        .sheet(item: $changing) { page in
            GymListView(focus: page.focus)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
        .sheet(isPresented: $adding, onDismiss: {
            if wantsOwn { wantsOwn = false; playing = GymPage(focus: nil) }
        }) {
            AddWorkoutSheet { wantsOwn = true; adding = false }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
    }

    /// One of your own gym days.
    @ViewBuilder
    private func gymDay(_ day: GymRotation.Day?, days: [GymRotation.Day]) -> some View {
        let going = model.activeGym
        let isGoing = going != nil && going?.focus == day?.focus
        Button { playing = GymPage(focus: day?.focus) } label: {
            picture((day?.focus ?? .fullBody).cover)
        }
        .buttonStyle(MoonButtonStyle())
        .accessibilityHidden(true)
        headline(day?.title ?? "Gym")
        statusLine(isGoing ? "You're busy with this one" : status(day, isNext: day == days.first, doneToday: days.contains { $0.daysAgo == 0 }))
        if !isGoing { recovery }
        Button { playing = GymPage(focus: day?.focus) } label: {
            startLabel(isGoing ? "Continue" : "Start")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("startGym")
        .padding(.top, 20)
        Button { changing = GymPage(focus: day?.focus) } label: {
            smallLabel("Change exercises", symbol: "slider.horizontal.3")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("changeGym")
        .padding(.top, 4)
    }

    /// A ready-made workout you added.
    @ViewBuilder
    private func ready(_ workout: Workout) -> some View {
        NavigationLink(value: TrainingView.Route.workout(workout.id)) {
            picture(workout.cover)
        }
        .buttonStyle(MoonButtonStyle())
        .accessibilityHidden(true)
        headline(workout.title)
        statusLine("\(workout.subtitle) · \(SessionBuilder.minutes(model.session(for: workout))) min")
        recovery
        NavigationLink(value: TrainingView.Route.workout(workout.id)) {
            startLabel("Start")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("startWorkout")
        .padding(.top, 20)
        Button {
            withAnimation(.snappy) {
                picked = nil
                TrainingLibrary.togglePin(workout.id, in: &model.settings.pinnedWorkouts)
            }
        } label: {
            smallLabel("Remove from this row", symbol: "minus.circle")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("removeWorkout")
        .padding(.top, 4)
    }

    private func picture(_ movement: Movement?) -> some View {
        Group {
            if let movement { FigureView(movement) }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 210)
        .contentShape(Rectangle())
    }

    private func headline(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(26))
            .foregroundStyle(Theme.paper)
            .multilineTextAlignment(.center)
            .padding(.top, 14)
            .accessibilityIdentifier("trainingHeadline")
    }

    private func statusLine(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(15, .medium))
            .foregroundStyle(Theme.mist)
            .multilineTextAlignment(.center)
            .padding(.top, 7)
    }

    @ViewBuilder
    private var recovery: some View {
        if let line = recoveryLine {
            Text(line.text)
                .font(.umbraWide(14, .medium))
                .foregroundStyle(line.color)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }

    private func startLabel(_ title: String) -> some View {
        Text(title)
            .font(.umbraWide(16, .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Theme.accent, in: Capsule())
    }

    private func smallLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.umbraWide(14, .semibold))
            .foregroundStyle(Theme.accent)
            .frame(height: 44)
            .contentShape(Rectangle())
    }

    /// Your days, the workouts you added and the plus. Slides sideways when it doesn't fit.
    private func pills(days: [GymRotation.Day], pinned: [Workout], day: GymRotation.Day?, workout: Workout?) -> some View {
        let row = HStack(spacing: 6) {
            ForEach(days) { other in
                Button { withAnimation(.snappy) { picked = .day(other.focus) } } label: { pill(other.focus.title, isOn: other.focus == day?.focus) }
                    .accessibilityAddTraits(other.focus == day?.focus ? .isSelected : [])
                    .accessibilityIdentifier("gymDay-\(other.focus.rawValue)")
            }
            ForEach(pinned) { other in
                Button { withAnimation(.snappy) { picked = .workout(other.id) } } label: { pill(other.shortTitle, isOn: other.id == workout?.id) }
                    .accessibilityAddTraits(other.id == workout?.id ? .isSelected : [])
                    .accessibilityIdentifier("gymDay-\(other.id)")
            }
            Button { adding = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 38, height: 38)
                    .overlay(Circle().stroke(Theme.accent.opacity(0.6), lineWidth: 1))
                    .contentShape(Circle())
            }
            .accessibilityLabel("Add a workout")
            .accessibilityIdentifier("gymDay-add")
        }
        .buttonStyle(.plain)
        .padding(.vertical, 1)
        return ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal) { row.padding(.horizontal, 1) }
                .scrollIndicators(.hidden)
        }
    }

    private func pill(_ title: String, isOn: Bool) -> some View {
        Text(title)
            .font(.umbraWide(13, .semibold))
            .foregroundStyle(isOn ? Theme.paper : Theme.mist)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(isOn ? Theme.cardRaised : .clear, in: Capsule())
            .contentShape(Capsule())
    }

    private func status(_ day: GymRotation.Day?, isNext: Bool, doneToday: Bool) -> String {
        guard let day else { return "Pick your own exercises" }
        guard isNext else { return day.lastText }
        return doneToday ? "Done for today. This one is next" : "Next up · \(day.lastText.lowercased())"
    }

    /// Only when recovery changes something.
    private var recoveryLine: (text: String, color: Color)? {
        guard let summary = model.summary(for: model.today), !summary.isDemo, let recovery = summary.recovery else { return nil }
        if recovery < 34 { return ("Recovery is low (\(Int(recovery))%). Skipping is fine: this one stays next.", Theme.amber) }
        if model.trainingToday.intensity == .push { return ("Recovery is high (\(Int(recovery))%): add a little weight or a set.", Theme.accent) }
        return nil
    }
}

/// Ready-made workouts to put in the row on top of Workouts, or your own pick of exercises.
private struct AddWorkoutSheet: View {
    /// "Pick my own exercises"
    let own: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Add a workout").font(.umbraWide(20)).foregroundStyle(Theme.paper)
                    Spacer()
                    Button("Done") { dismiss() }
                        .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("closeAddWorkout")
                }
                .padding(.bottom, 12)
                ForEach(TrainingLibrary.addable) { workout in
                    let isIn = model.settings.pinnedWorkouts.contains(workout.id)
                    Button {
                        withAnimation(.snappy) { TrainingLibrary.togglePin(workout.id, in: &model.settings.pinnedWorkouts) }
                    } label: {
                        HStack(spacing: 14) {
                            if let cover = workout.cover { FigureView(cover).frame(width: 56, height: 56) }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(workout.title).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                                Text(workout.subtitle).font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
                            }
                            .multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: isIn ? "checkmark.circle.fill" : "plus.circle")
                                .font(.system(size: 22))
                                .foregroundStyle(Theme.accent)
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(isIn ? .isSelected : [])
                    .accessibilityIdentifier("addWorkout-\(workout.id)")
                    RowDivider()
                }
                Button(action: own) {
                    Label("Pick my own exercises", systemImage: "square.and.pencil")
                        .font(.umbraWide(15, .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(height: 54)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("gymDay-other")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }
}

private extension GymFocus {
    /// The move that stands for this day.
    var cover: Movement? {
        let id: String
        switch self {
        case .chest: id = "push-up"
        case .back: id = "pull-up"
        case .shoulders, .rearDelts: id = "ytw"
        case .lower: id = "split-squat"
        case .arms, .biceps, .triceps, .forearms: id = "wrist-eccentric"
        case .core: id = "pallof-press"
        case .upper: id = "landmine-press"
        case .fullBody: id = "trap-bar-deadlift"
        }
        return TrainingLibrary.movement(id)
    }
}
