import SwiftUI
import UmbraKit

/// Under the rings, like WHOOP: the Stress Monitor (stress right now, 0–3) and the
/// Health Monitor (how many of your five vitals are in your normal range).
struct MonitorTiles: View {
    let state: HealthState
    var onStress: () -> Void
    var onHealth: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onStress) { stressTile }
                .buttonStyle(.plain)
                .accessibilityIdentifier("stressMonitorTile")
            Button(action: onHealth) { healthTile }
                .buttonStyle(.plain)
                .accessibilityIdentifier("healthMonitorTile")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var stressTile: some View {
        let score = state.stress.score
        return VStack(alignment: .leading, spacing: 10) {
            tileTitle("STRESS MONITOR")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(state.stress.value)
                    .font(.umbraNumber(24))
                    .foregroundStyle(Theme.paper)
                if score != nil {
                    Text(state.stress.level.uppercased())
                        .font(.umbraWide(11, .bold))
                        .tracking(1.2)
                        .foregroundStyle(score.map(Theme.stress) ?? Theme.mist)
                }
            }
            StressGauge(score: score)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Stress monitor, \(state.stress.value), \(state.stress.level)")
    }

    private var healthTile: some View {
        let known = state.metrics.filter { $0.status != .calibrating }
        let fine = known.filter { $0.status == .inRange }.count
        let calibrating = !state.monitor.isDone || known.isEmpty
        let allFine = !calibrating && fine == known.count
        return VStack(alignment: .leading, spacing: 10) {
            tileTitle("HEALTH MONITOR")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if calibrating {
                    Text("\(state.monitor.nightsLeft)")
                        .font(.umbraNumber(24))
                        .foregroundStyle(Theme.paper)
                    Text(state.monitor.nightsLeft == 1 ? "NIGHT LEFT" : "NIGHTS LEFT")
                        .font(.umbraWide(11, .bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.mist)
                } else {
                    Text("\(fine)/\(known.count)")
                        .font(.umbraNumber(24))
                        .foregroundStyle(Theme.paper)
                    Image(systemName: allFine ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(allFine ? Theme.jade : Theme.amber)
                }
            }
            Text(calibrating ? "Calibrating" : "Within range")
                .font(.umbraWide(12, .medium))
                .foregroundStyle(Theme.mist)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Health monitor, \(state.monitorSummary)")
    }

    private func tileTitle(_ text: String) -> some View {
        HStack {
            Text(text).umbraLabelStyle().lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.mist)
        }
    }
}

/// A thin 0–3 bar in three parts (low, medium, high) with a dot where stress is now.
struct StressGauge: View {
    let score: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                HStack(spacing: 3) {
                    Capsule().fill(Theme.jade.opacity(0.45))
                    Capsule().fill(Theme.amber.opacity(0.45))
                    Capsule().fill(Theme.crimson.opacity(0.45))
                }
                .frame(height: 4)
                if let score {
                    Circle()
                        .fill(Theme.paper)
                        .frame(width: 10, height: 10)
                        .offset(x: max(0, min(width - 10, width * score / 3 - 5)))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}
