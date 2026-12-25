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

            // The plan sits at the top and the controls at the bottom, near your thumb. On a tall iPhone the room
            // that's left is shared between the parts; on a small one the page scrolls.
            GeometryReader { page in
                ScrollView {
                    VStack(spacing: 12) {
                        Group {
                            switch model.settings.sleepPlannerStyle {
                            case .cat: MeterPlan(plan: plan) { pickingTime = true }
                            case .classic: ClassicPlan(plan: plan) { pickingTime = true }
                            }
                        }
                        Spacer(minLength: 16)

                        GoalCard(plan: plan) { goal in
                            withAnimation(.snappy) { model.settings.sleepGoal = goal }
                        }
                        InfoCard(title: "SLEEP NEEDED", detail: plan.needDetail) {
                            Text(plan.sleepNeeded)
                                .font(.umbraNumber(26))
                                .foregroundStyle(Theme.paper)
                        }
                        AlarmRow(plan: plan, isOn: $model.settings.alarmIsOn)
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                    .frame(minHeight: page.size.height)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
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

// MARK: - The meter page

/// A meter of how much of your sleep you get, with the Coach's animal resting on top, and the three times below it.
private struct MeterPlan: View {
    let plan: SleepPlanState
    let onWakeTime: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 28)
            VStack(spacing: 0) {
                RestingAnimal(rest: plan.rest)
                    // The paws rest on the bar.
                    .padding(.bottom, -5)
                    .zIndex(1)
                SleepMeter(percent: plan.percent)
            }
            Spacer(minLength: 28)
            HStack(alignment: .top, spacing: 8) {
                PlanTime(title: "BEDTIME", symbol: "moon", time: plan.bedtime, alignment: .leading)
                    .accessibilityIdentifier("plannedBedtime")
                PlanTime(title: "IN BED", time: plan.timeInBed, alignment: .center)
                WakeTimeButton(plan: plan, action: onWakeTime)
            }
        }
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

/// The Coach's animal: heavy eyes after a short night, a nap after a good one, tucked in bed with a nightcap after a full one.
private struct RestingAnimal: View {
    let rest: SleepPlanState.Rest
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isStill: Bool { reduceMotion || AppModel.isUITesting }

    var body: some View {
        // The drawings change 6 times a second, so drawing more often would be a waste.
        TimelineView(.animation(minimumInterval: 1.0 / 6, paused: isStill)) { context in
            if let picture = model.settings.coachAnimal.resting(rest) {
                Image(uiImage: picture.frame(at: isStill ? 1 : context.date.timeIntervalSinceReferenceDate))
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
            }
        }
        // The top of the drawings may stick out; only a nightcap, stars and z's get there.
        .frame(height: 60, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// A label with a time below it. As a button the time sits in a pill, in the accent colour, with little arrows.
private struct PlanTime: View {
    let title: String
    var symbol: String?
    let time: String
    let alignment: HorizontalAlignment
    var isButton = false

    var body: some View {
        VStack(alignment: alignment, spacing: isButton ? 9 : 14) {
            HStack(spacing: 8) {
                if alignment == .leading { icon }
                Text(title).umbraLabelStyle()
                if alignment == .trailing { icon }
            }
            .frame(height: 16)
            if isButton {
                HStack(spacing: 6) {
                    number(size: time.count > 5 ? 24 : 32)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12)
                .frame(height: 48)
                .background(Theme.accent.opacity(0.14), in: Capsule())
            } else {
                number(size: time.count > 5 ? 28 : 38)
                    .foregroundStyle(Theme.paper)
                    .frame(height: 38)
            }
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .accessibilityElement(children: .combine)
    }

    /// "11:11 PM" is wider than "23:11", so it's smaller.
    private func number(size: CGFloat) -> some View {
        Text(time)
            .font(.umbraNumber(size))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    @ViewBuilder private var icon: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Theme.moon)
        }
    }
}

/// The wake time, the only one you set yourself. It looks like a button; the other times are plain text.
private struct WakeTimeButton: View {
    let plan: SleepPlanState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            PlanTime(title: "WAKE UP", symbol: "sunrise", time: plan.wakeTime, alignment: .trailing, isButton: true)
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

/// The alarm closes the page: a bell that lights up when it's on, what will happen, and the switch.
private struct AlarmRow: View {
    let plan: SleepPlanState
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: isOn ? "alarm.waves.left.and.right.fill" : "alarm")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(isOn ? Theme.ink : Theme.mist)
                .frame(width: 46, height: 46)
                .background(isOn ? Theme.accent : Theme.cardRaised, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(isOn ? "Alarm at \(plan.wakeTime)" : "Alarm off")
                    .font(.umbraWide(16, .semibold))
                    .foregroundStyle(Theme.paper)
                Text(isOn ? "Your band wakes you by buzzing" : "Your band won't wake you")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle("Alarm", isOn: $isOn)
                .labelsHidden()
                .tint(Theme.accent)
                .accessibilityIdentifier("alarmToggle")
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
