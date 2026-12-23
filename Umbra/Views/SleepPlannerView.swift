import SwiftUI
import UmbraKit

/// The alarm page, laid out like WHOOP's Sleep Planner: what time to go to bed,
/// the night drawn as a bar from bedtime to wake time, and the alarm controls at the bottom.
/// Every change is saved right away; closing the page sends the alarm to the band.
struct SleepPlannerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pickingTime = false
    @State private var showModeInfo = false

    var body: some View {
        @Bindable var model = model
        let plan = model.sleepPlan

        VStack(spacing: 0) {
            ZStack {
                Text("SLEEP PLANNER")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button {
                        model.applyAlarmToBand()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closePlanner")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(spacing: 0) {
                    Image(uiImage: Theme.logoMark())
                        .resizable()
                        .scaledToFit()
                        .frame(width: 48, height: 48)
                        .padding(.top, 28)
                        .accessibilityHidden(true)

                    Text(plan.alarmIsOn ? plan.headline : "Turn your alarm on to plan tonight's sleep.")
                        .font(.umbraWide(19, .semibold))
                        .foregroundStyle(Theme.paper)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                        .padding(.top, 20)
                        .accessibilityIdentifier("planHeadline")

                    GoalButton(goal: plan.goal) {
                        withAnimation(.snappy) { model.settings.sleepGoal = plan.goal.next }
                    }
                    .padding(.top, 44)

                    NightBar(plan: plan)
                        .padding(.top, 48)
                        .padding(.horizontal, 28)
                        .opacity(plan.alarmIsOn ? 1 : 0.35)
                }
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)

            AlarmPanel(
                plan: plan,
                isOn: $model.settings.alarmIsOn,
                onMode: { showModeInfo = true },
                onWakeTime: { pickingTime = true }
            )
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(isPresented: $pickingTime) {
            WakeTimeSheet()
                .presentationDetents([.height(320)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
        .alert("Exact time", isPresented: $showModeInfo) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your band vibrates at exactly your wake time. A smart alarm that wakes you in light sleep comes later.")
        }
    }
}

/// "TOMORROW I WANT TO" + a button that steps through Peak, Perform and Get by.
private struct GoalButton: View {
    let goal: SleepGoal
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Text("TOMORROW I WANT TO")
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
            ZStack {
                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)
                Button(action: action) {
                    Text(goal.intent.uppercased())
                        .font(.umbraWide(14))
                        .tracking(1.6)
                        .foregroundStyle(Theme.paper)
                        .padding(.horizontal, 28)
                        .frame(height: 46)
                        .background(Theme.ink, in: Capsule())
                        .overlay(Capsule().stroke(Theme.paper, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sleep goal \(goal.title). Tap to change")
                .accessibilityIdentifier("goalButton")
            }
            Text("\(Int((goal.fraction * 100).rounded()))% of the sleep you need")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
    }
}

/// Bedtime and wake time with the night between them as a striped bar.
private struct NightBar: View {
    let plan: SleepPlanState

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                TimeLabel(time: plan.bedtime, title: "SUGGESTED\nBEDTIME", alignment: .leading)
                    .accessibilityIdentifier("plannedBedtime")
                Spacer()
                TimeLabel(time: plan.wakeTime, title: "YOUR\nWAKE TIME", alignment: .trailing)
            }

            HStack {
                DashedLine().frame(width: 1, height: 34)
                Spacer()
                DashedLine().frame(width: 1, height: 34)
            }
            .padding(.horizontal, 2)
            .padding(.top, 10)

            Text("TIME IN BED")
                .font(.umbraWide(11))
                .tracking(1.4)
                .foregroundStyle(Theme.paper)
                .padding(.top, -24)

            ZStack {
                HatchedBar()
                    .frame(height: 30)
                    .overlay(alignment: .leading) { Rectangle().fill(Theme.paper).frame(width: 3) }
                    .overlay(alignment: .trailing) { Rectangle().fill(Theme.paper).frame(width: 3) }
                Text(plan.timeInBed)
                    .font(.umbraNumber(22))
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 20)
                    .frame(height: 42)
                    .background(Theme.ink, in: Capsule())
                    .overlay(Capsule().stroke(Theme.paper, lineWidth: 2))
                    .accessibilityLabel("Time in bed \(plan.timeInBed)")
            }
            .padding(.top, 6)
        }
    }
}

private struct TimeLabel: View {
    let time: String
    let title: String
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 6) {
            Text(time)
                .font(.umbraNumber(38))
                .foregroundStyle(Theme.paper)
            Text(title)
                .font(.umbraWide(11))
                .tracking(1.4)
                .foregroundStyle(Theme.mist)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        }
    }
}

private struct DashedLine: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0.5, y: 0))
                path.addLine(to: CGPoint(x: 0.5, y: proxy.size.height))
            }
            .stroke(Theme.mist, style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        }
    }
}

/// Diagonal grey stripes, like WHOOP's time-in-bed bar.
struct HatchedBar: View {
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

/// The panel at the bottom: alarm switch, mode and wake time.
private struct AlarmPanel: View {
    let plan: SleepPlanState
    @Binding var isOn: Bool
    let onMode: () -> Void
    let onWakeTime: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Text("ALARM")
                    .font(.umbraWide(15))
                    .tracking(1.8)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Image(systemName: "alarm")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(Theme.paper)
                    Spacer()
                    Toggle("Alarm", isOn: $isOn)
                        .labelsHidden()
                        .tint(Theme.accent)
                        .accessibilityIdentifier("alarmToggle")
                }
            }

            HStack(spacing: 12) {
                PanelCard(title: "ALARM SET TO", value: plan.alarmMode.uppercased(), action: onMode)
                    .accessibilityIdentifier("alarmModeCard")
                PanelCard(title: "WAKE TIME SET TO", value: plan.wakeTime, isNumber: true, action: onWakeTime)
                    .accessibilityIdentifier("wakeTimeCard")
            }
            .disabled(!isOn)
            .opacity(isOn ? 1 : 0.4)
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, 8)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Theme.cardRaised)
                .ignoresSafeArea(edges: .bottom)
        )
    }
}

private struct PanelCard: View {
    let title: String
    let value: String
    var isNumber = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(title)
                    .font(.umbraWide(11))
                    .tracking(1.2)
                    .foregroundStyle(Theme.mist)
                Text(value)
                    .font(isNumber ? .umbraNumber(20) : .umbraWide(14))
                    .tracking(isNumber ? 0 : 1.2)
                    .foregroundStyle(Theme.paper)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 78)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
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
