import SwiftUI
import UmbraKit

/// The alarm page: when to go to bed, how much of your sleep that gives, and the alarm.
/// The top comes in two styles (Profile → Appearance); the controls below are the same.
/// Every change is saved right away; closing the page sends the alarm to the band.
struct SleepPlannerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pickingTime = false

    var body: some View {
        @Bindable var model = model
        let plan = model.sleepPlan

        VStack(spacing: 0) {
            PageHeader(title: "SLEEP PLANNER", id: "closePlanner") {
                model.applyAlarmToBand()
                dismiss()
            }

            ScrollView {
                VStack(spacing: 12) {
                    Group {
                        switch model.settings.sleepPlannerStyle {
                        case .cat: CatPlan(plan: plan) { pickingTime = true }
                        case .classic: ClassicPlan(plan: plan) { pickingTime = true }
                        }
                    }
                    .padding(.bottom, 16)

                    GoalCard(plan: plan) { goal in
                        withAnimation(.snappy) { model.settings.sleepGoal = goal }
                    }
                    InfoCard(title: "SLEEP NEEDED", detail: plan.needDetail) {
                        Text(plan.sleepNeeded)
                            .font(.umbraNumber(26))
                            .foregroundStyle(Theme.paper)
                    }
                    InfoCard(title: "ALARM", detail: plan.alarmIsOn ? "Your band buzzes at \(plan.wakeTime)" : "Off") {
                        Toggle("Alarm", isOn: $model.settings.alarmIsOn)
                            .labelsHidden()
                            .tint(Theme.accent)
                            .accessibilityIdentifier("alarmToggle")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: model.settings.sleepGoal)
        .sheet(isPresented: $pickingTime) {
            WakeTimeSheet()
                .presentationDetents([.height(320)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }
}

// MARK: - The cat's page

/// A meter of how much of your sleep you get, with the cat resting on top, and the three times below it.
private struct CatPlan: View {
    let plan: SleepPlanState
    let onWakeTime: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            VStack(spacing: 0) {
                RestingCat(rest: plan.rest)
                    // Her paws rest on the bar.
                    .padding(.bottom, -5)
                    .zIndex(1)
                SleepMeter(percent: plan.percent)
            }
            HStack(alignment: .top, spacing: 8) {
                PlanTime(title: "BEDTIME", symbol: "moon", time: plan.bedtime, alignment: .leading)
                    .accessibilityIdentifier("plannedBedtime")
                PlanTime(title: "IN BED", time: plan.timeInBed, alignment: .center)
                WakeTimeButton(plan: plan, action: onWakeTime)
            }
        }
        .padding(.top, 24)
    }
}

/// Half a ring, like the ones on Home, that fills from the left.
private struct SleepMeter: View {
    let percent: Int
    @State private var shown = 0.0

    private static let diameter: CGFloat = 300, line: CGFloat = 12

    var body: some View {
        ZStack(alignment: .top) {
            arc(to: 1).stroke(Theme.hairline, style: stroke)
            arc(to: shown).stroke(
                LinearGradient(colors: [Theme.indigo, Theme.moon, Theme.accent], startPoint: .leading, endPoint: .trailing),
                style: stroke
            )
            VStack(spacing: 12) {
                Text("\(percent)%")
                    .font(.umbraNumber(56))
                    .foregroundStyle(Theme.paper)
                    .contentTransition(.numericText())
                Text("OF YOUR SLEEP NEED").umbraLabelStyle()
            }
            .padding(.top, 62)
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .padding(Self.line / 2)
        // Only the top half has anything in it.
        .frame(height: (Self.diameter + Self.line) / 2 + Self.line / 2, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(percent)% of your sleep need")
        .accessibilityIdentifier("sleepMeter")
        .onAppear { fill(percent) }
        .onChange(of: percent) { _, new in fill(new) }
    }

    private var stroke: StrokeStyle { StrokeStyle(lineWidth: Self.line, lineCap: .round) }

    /// A circle starts on the right and goes round clockwise, so its second half is the top one, from left to right.
    private func arc(to share: Double) -> some Shape { Circle().trim(from: 0.5, to: 0.5 + share / 2) }

    private func fill(_ percent: Int) {
        withAnimation(.easeOut(duration: 0.7)) { shown = Double(percent) / 100 }
    }
}

/// Umbra's cat (or your own Coach picture): heavy eyes after a short night, fast asleep after a full one.
private struct RestingCat: View {
    let rest: SleepPlanState.Rest
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isStill: Bool { reduceMotion || AppModel.isUITesting }

    var body: some View {
        // Her drawings change 6 times a second, so drawing more often would be a waste.
        TimelineView(.animation(minimumInterval: 1.0 / 6, paused: isStill)) { context in
            if let picture = model.avatar.resting(rest) {
                Image(uiImage: picture.frame(at: isStill ? 1 : context.date.timeIntervalSinceReferenceDate))
                    .interpolation(model.avatar.isCustom ? .medium : .none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
            }
        }
        // The empty top of her drawings may stick out; only the z's get there.
        .frame(height: 60, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var size: CGFloat { model.avatar.isCustom ? 52 : 96 }
}

/// A label with a time below it.
private struct PlanTime: View {
    let title: String
    var symbol: String?
    let time: String
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 14) {
            HStack(spacing: 8) {
                if alignment == .leading { icon }
                Text(title).umbraLabelStyle()
                if alignment == .trailing { icon }
            }
            .frame(height: 16)
            Text(time)
                // "11:11 PM" is wider than "23:11".
                .font(.umbraNumber(time.count > 5 ? 28 : 38))
                .foregroundStyle(Theme.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: 38)
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var icon: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Theme.moon)
        }
    }
}

/// The wake time. Tap it to change it.
private struct WakeTimeButton: View {
    let plan: SleepPlanState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .trailing, spacing: 6) {
                PlanTime(title: "WAKE UP", symbol: "sunrise", time: plan.wakeTime, alignment: .trailing)
                Text("Tap to edit")
                    .font(.umbraWide(12, .medium))
                    .foregroundStyle(Theme.mist)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Wake up \(plan.wakeTime). Edit")
        .accessibilityIdentifier("wakeTimeCard")
    }
}

// MARK: - The classic page

/// The first design: the plan in a sentence, and the night as a striped bar from bedtime to wake time.
private struct ClassicPlan: View {
    let plan: SleepPlanState
    let onWakeTime: () -> Void
    /// So the logo is the one of the app icon you picked.
    @AppStorage(AppIconPicker.storageKey) private var appIconID = AppIconPicker.currentID

    var body: some View {
        VStack(spacing: 32) {
            VStack(spacing: 20) {
                Image(uiImage: Theme.logoMark(appIconID: appIconID))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)
                Text(plan.headline)
                    .font(.umbraWide(19, .semibold))
                    .foregroundStyle(Theme.paper)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            HStack(alignment: .top, spacing: 8) {
                PlanTime(title: "BEDTIME", symbol: "moon", time: plan.bedtime, alignment: .leading)
                    .accessibilityIdentifier("plannedBedtime")
                WakeTimeButton(plan: plan, action: onWakeTime)
            }
            ZStack {
                HatchedBar()
                    .frame(height: 30)
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.paper).frame(width: 3) }
                    .overlay(alignment: .trailing) { Rectangle().fill(Theme.paper).frame(width: 3) }
                Text("\(plan.timeInBed) in bed")
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 20)
                    .frame(height: 42)
                    .background(Theme.ink, in: Capsule())
                    .overlay(Capsule().stroke(Theme.paper, lineWidth: 2))
            }
        }
        .padding(.top, 24)
    }
}

/// Diagonal grey stripes, like WHOOP's time-in-bed bar.
private struct HatchedBar: View {
    var body: some View {
        // Read here, not inside the drawing, so a new theme redraws it.
        let back = Theme.card, stripe = Theme.mist.opacity(0.45)
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(back))
            var stripes = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                stripes.move(to: CGPoint(x: x, y: size.height))
                stripes.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 9
            }
            context.stroke(stripes, with: .color(stripe), lineWidth: 3)
        }
    }
}

// MARK: - Below both

/// "TOMORROW I WANT TO": one tap picks how much sleep to aim for.
private struct GoalCard: View {
    let plan: SleepPlanState
    let choose: (SleepGoal) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("TOMORROW I WANT TO").umbraLabelStyle()
            HStack(spacing: 8) {
                // From the least sleep to the most, the way the meter fills.
                ForEach(SleepGoal.allCases.reversed(), id: \.self) { goal in
                    Chip(title: goal.title, isOn: plan.goal == goal, id: "goal-\(goal.rawValue)") { choose(goal) }
                }
            }
            if plan.bedtimeHasPassed {
                Text("Your bedtime has passed. This is what you still get if you go now.")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .umbraCard()
    }
}

/// A title with a line below it, and one thing on the right.
private struct InfoCard<Trailing: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).umbraLabelStyle()
                Text(detail)
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing()
        }
        .umbraCard()
    }
}

/// A small wheel to pick the wake time.
private struct WakeTimeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var time: Binding<Date> {
        Binding(
            get: {
                model.calendar.date(bySettingHour: model.settings.alarmHour, minute: model.settings.alarmMinute, second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let parts = model.calendar.dateComponents([.hour, .minute], from: newValue)
                model.settings.alarmHour = parts.hour ?? 7
                model.settings.alarmMinute = parts.minute ?? 0
            }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Wake time")
                    .font(.umbraWide(17, .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("wakeTimeDone")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            DatePicker("Wake time", selection: time, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .colorScheme(Theme.colorScheme)
                .padding(.horizontal, 24)
        }
    }
}
