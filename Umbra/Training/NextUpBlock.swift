import SwiftUI
import UmbraKit

/// The top of Workouts: the gym day you did longest ago, one button to start it, and your other days under it.
struct NextUpBlock: View {
    @Environment(AppModel.self) private var model
    @State private var picked: GymFocus?
    @State private var playing: GymPage?
    @State private var changing: GymPage?

    /// A gym day to open. No focus: something else than your usual days.
    private struct GymPage: Identifiable {
        let focus: GymFocus?
        var id: String { focus?.rawValue ?? "other" }
    }

    var body: some View {
        let days = model.gymRotation.days
        let going = model.activeGym
        // The one you tapped, else the session you're in, else the next one. A session of something else has no day.
        let day = days.first { $0.focus == (picked ?? going?.focus) } ?? (picked == nil && going != nil ? nil : days.first)
        let isGoing = going != nil && going?.focus == day?.focus
        VStack(spacing: 0) {
            Button { playing = GymPage(focus: day?.focus) } label: {
                Group {
                    if let cover = (day?.focus ?? .fullBody).cover { FigureView(cover) }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 210)
                .contentShape(Rectangle())
            }
            .buttonStyle(MoonButtonStyle())
            .accessibilityHidden(true)
            Text(day?.title ?? "Gym")
                .font(.umbraWide(26))
                .foregroundStyle(Theme.paper)
                .multilineTextAlignment(.center)
                .padding(.top, 14)
                .accessibilityIdentifier("trainingHeadline")
            Text(isGoing ? "You're busy with this one" : status(day, isNext: day == days.first, doneToday: days.contains { $0.daysAgo == 0 }))
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .padding(.top, 7)
            if !isGoing, let line = recoveryLine {
                Text(line.text)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(line.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            Button { playing = GymPage(focus: day?.focus) } label: {
                Text(isGoing ? "Continue" : "Start")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("startGym")
            .padding(.top, 20)
            Button { changing = GymPage(focus: day?.focus) } label: {
                Label("Change exercises", systemImage: "slider.horizontal.3")
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("changeGym")
            .padding(.top, 4)
            HStack(spacing: 6) {
                ForEach(days) { other in
                    Button { withAnimation(.snappy) { picked = other.focus } } label: { pill(other.focus.title, isOn: other.focus == day?.focus) }
                        .accessibilityAddTraits(other.focus == day?.focus ? .isSelected : [])
                        .accessibilityIdentifier("gymDay-\(other.focus.rawValue)")
                }
                // Something you don't usually do. Do it more often and it becomes one of your days.
                Button { playing = GymPage(focus: nil) } label: { pill("Other", isOn: day == nil) }
                    .accessibilityIdentifier("gymDay-other")
            }
            .buttonStyle(.plain)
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
    }

    private func pill(_ title: String, isOn: Bool) -> some View {
        Text(title)
            .font(.umbraWide(13, .semibold))
            .foregroundStyle(isOn ? Theme.paper : Theme.mist)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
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
