import SwiftUI
import UmbraKit

/// The Training tab: Workouts and Stretching behind one switch, and Injuries if you switched that on.
struct TrainingView: View {
    enum Section: String, CaseIterable { case workouts = "Workouts", stretching = "Stretching", injuries = "Injuries" }

    @State private var section: Section = .workouts
    @Environment(AppModel.self) private var model

    private var sections: [Section] { Section.allCases.filter { $0 != .injuries || model.settings.injuriesEnabled } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("TRAINING")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 14)
                    .padding(.bottom, 20)
                SectionSwitch(sections: sections, selection: $section)
                switch section {
                case .workouts: WorkoutsSection()
                case .stretching: StretchingSection()
                case .injuries: InjuriesSection()
                }
            }
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.settings.injuriesEnabled) { _, on in
                if !on, section == .injuries { section = .workouts }
            }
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
                    case .logbook:
                        LogbookView()
                    case .gym:
                        GymAndPlanView()
                    case .gymSetup:
                        GymSetupView()
                    case .week:
                        WeekPlanView()
                    case .setup:
                        TrainingSetupView()
                    case .shoes:
                        ShoeGuideView()
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
    }

    enum Route: Hashable {
        case workout(String), routine(String), exercises, stretches, daily, logbook, gym, gymSetup, week, setup, shoes
    }
}

/// The page names over a thin line; the blue part slides to the one you're on.
private struct SectionSwitch: View {
    let sections: [TrainingView.Section]
    @Binding var selection: TrainingView.Section
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 0) {
            ForEach(sections, id: \.self) { section in
                let on = selection == section
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = section }
                } label: {
                    VStack(spacing: 11) {
                        Text(section.rawValue)
                            .font(.umbraWide(14, .semibold))
                            .foregroundStyle(on ? Theme.paper : Theme.mist)
                        ZStack {
                            Rectangle().fill(Theme.hairline).frame(height: 1)
                            if on {
                                Capsule().fill(Theme.accent).frame(height: 2)
                                    .matchedGeometryEffect(id: "line", in: underline)
                            }
                        }
                        .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("section-\(section.rawValue.lowercased())")
            }
        }
        .padding(.horizontal, 20)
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
