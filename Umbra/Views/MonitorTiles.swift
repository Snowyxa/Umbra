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
            Button(action: onHealth) { healthTile }
                .buttonStyle(.plain)
                .accessibilityIdentifier("healthMonitorTile")
            Button(action: onStress) { stressTile }
                .buttonStyle(.plain)
                .accessibilityIdentifier("stressMonitorTile")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// WHOOP's tile: title with a chevron, then a small coloured square and two lines.
    private func tile(_ title: String, @ViewBuilder badge: () -> some View, headline: String, color: Color, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.umbraWide(12, .bold))
                    .tracking(1.4)
                    .foregroundStyle(Theme.paper)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.mist)
            }
            HStack(spacing: 10) {
                badge()
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(headline)
                        .font(.umbraWide(12, .bold))
                        .tracking(0.8)
                        .foregroundStyle(color)
                    Text(detail)
                        .font(.umbraWide(12, .medium))
                        .foregroundStyle(Theme.paper.opacity(0.85))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(14)
        .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var healthTile: some View {
        let known = state.metrics.filter(\.status.isKnown)
        let fine = known.filter { $0.status == .inRange }.count
        let calibrating = !state.monitor.isDone
        let empty = !calibrating && known.isEmpty
        let allFine = !calibrating && !empty && fine == known.count
        let color = calibrating || empty ? Theme.mist : (allFine ? Theme.connected : Theme.amber)
        return tile("HEALTH MONITOR", badge: {
            Image(systemName: calibrating ? "hourglass" : empty ? "minus" : (allFine ? "checkmark" : "exclamationmark"))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
        }, headline: calibrating ? "CALIBRATING" : empty ? "NO READING" : (allFine ? "WITHIN RANGE" : "OUT OF RANGE"),
           color: color,
           detail: calibrating ? state.monitor.text : empty ? "Last night" : "\(fine)/\(known.count) Metrics")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Health monitor, \(state.monitorSummary)")
    }

    private var stressTile: some View {
        let score = state.stress.score
        let color = score.map(Theme.stress) ?? Theme.mist
        return tile("STRESS MONITOR", badge: {
            Text(state.stress.value)
                .font(.umbraNumber(15))
                .foregroundStyle(color)
        }, headline: score == nil && !state.stress.isCalibrating ? "NO DATA" : state.stress.level.uppercased(), color: color,
           detail: score == nil && !state.stress.isCalibrating ? "Not measured yet" : state.stress.time)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Stress monitor, \(state.stress.value), \(state.stress.level)")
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
