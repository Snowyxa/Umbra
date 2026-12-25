import SwiftUI
import UmbraKit

/// How hard the band wakes you, and a way to feel it: pick a strength, try it, answer whether you felt it.
struct AlarmVibrationCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let connected = model.band.status.connection == .connected
        // Only a running test counts down; without one there's nothing to redraw. (`max`: the first moment of a
        // test must not still show the hour-old time from before it.)
        let isTesting = model.alarmTestEnds != nil
        TimelineView(.periodic(from: .now, by: isTesting ? 0.25 : 3600)) { context in
            let phase = AlarmTest.phase(fireAt: model.alarmTestEnds, now: max(context.date, .now))
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("ALARM VIBRATION")
                        .font(.umbraWide(14))
                        .tracking(1.2)
                        .foregroundStyle(Theme.paper)
                    Text(model.settings.alarmStrength.detail)
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                        .contentTransition(.opacity)
                }

                StrengthPicker(selection: model.settings.alarmStrength) { strength in
                    withAnimation(.snappy(duration: 0.25)) { model.setAlarmStrength(strength) }
                }
                .disabled(phase != .idle)
                .opacity(phase == .idle ? 1 : 0.45)

                TestStrip(phase: phase, connected: connected)

                if model.alarmTestMissed, phase == .idle {
                    Text("Didn't feel it? Wear the band snug and try a stronger level. If Maximum stays silent too, export the error log and send it to Claude.")
                        .font(.footnote)
                        .foregroundStyle(Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .animation(.snappy(duration: 0.3), value: phase == .idle)
        }
        .sensoryFeedback(.selection, trigger: model.settings.alarmStrength)
        Text("A test uses the band's own alarm, so it takes 10 seconds. Your real alarm is put back right after. The phone also rings 2 minutes after every real alarm, as a backup.")
            .font(.umbraWide(13, .medium))
            .foregroundStyle(Theme.mist)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
    }
}

/// Four levels side by side, each with bars that grow with the strength.
private struct StrengthPicker: View {
    let selection: AlarmProtocol.Strength
    let choose: (AlarmProtocol.Strength) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AlarmProtocol.Strength.allCases, id: \.self) { strength in
                let selected = strength == selection
                Button { choose(strength) } label: {
                    VStack(spacing: 10) {
                        HStack(alignment: .center, spacing: 3) {
                            ForEach(0..<5, id: \.self) { bar in
                                Capsule()
                                    .fill(selected ? Theme.ink : Theme.accent.opacity(0.75))
                                    .frame(width: 3, height: Self.height(bar: bar, level: strength.level))
                            }
                        }
                        .frame(height: 30)
                        Text(strength == .maximum ? "Max" : strength.title)
                            .font(.umbraWide(12, .semibold))
                            .foregroundStyle(selected ? Theme.ink : Theme.mist)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(selected ? Theme.accent : Theme.cardRaised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(strength.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("alarmStrength-\(strength.rawValue)")
            }
        }
    }

    /// A little sound-wave shape: tallest in the middle, taller for stronger levels.
    private static func height(bar: Int, level: Int) -> CGFloat {
        let shape: [CGFloat] = [0.45, 0.75, 1, 0.75, 0.45]
        return max(4, shape[bar] * CGFloat(6 + level * 6))
    }
}

/// One line that changes with the test: button → countdown → buzzing → "Did you feel it?".
private struct TestStrip: View {
    @Environment(AppModel.self) private var model
    let phase: AlarmTest.Phase
    let connected: Bool

    var body: some View {
        Group {
            switch phase {
            case .idle:
                Button { _ = model.testBandAlarm() } label: {
                    Label(connected ? "Try it on my wrist" : "Connect your band to try it", systemImage: "applewatch.radiowaves.left.and.right")
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(connected ? Theme.accent : Theme.mist)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .overlay(Capsule().stroke(connected ? Theme.accent.opacity(0.7) : Theme.hairline, lineWidth: 1))
                        .contentShape(Capsule())
                }
                .disabled(!connected)
                .accessibilityIdentifier("testAlarm")

            case .countdown(let seconds, let progress):
                HStack(spacing: 14) {
                    ZStack {
                        Circle().stroke(Theme.hairline, lineWidth: 3)
                        Circle().trim(from: 0, to: progress)
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.25), value: progress)
                        Text("\(seconds)").font(.umbraNumber(17)).foregroundStyle(Theme.paper)
                    }
                    .frame(width: 44, height: 44)
                    Text("Keep your band on your wrist…")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.paper)
                    Spacer(minLength: 0)
                }
                .frame(height: 52)

            case .buzzing:
                HStack(spacing: 14) {
                    Image(systemName: "waveform")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .symbolEffect(.variableColor.iterative)
                        .frame(width: 44)
                    Text("Buzzing now")
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(Theme.paper)
                    Spacer(minLength: 0)
                    answer("Stop", filled: true) { model.finishAlarmTest(felt: true) }
                }
                .frame(height: 52)

            case .asking:
                HStack(spacing: 10) {
                    Text("Did you feel it?")
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(Theme.paper)
                    Spacer(minLength: 0)
                    answer("No", filled: false) { model.finishAlarmTest(felt: false) }
                    answer("Yes", filled: true) { model.finishAlarmTest(felt: true) }
                }
                .frame(height: 52)
            }
        }
        .buttonStyle(.plain)
    }

    private func answer(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(filled ? Theme.ink : Theme.paper)
                .padding(.horizontal, 20)
                .frame(height: 40)
                .background(filled ? Theme.accent : Theme.cardRaised, in: Capsule())
                .contentShape(Capsule())
        }
    }
}
