import SwiftUI
import UmbraKit

/// WHOOP-style Health Monitor: live heart rate on top, last night's five numbers below in tiles.
/// Opened from the Health tab's Health Monitor card and from the live BPM pill on Home.
///
/// Only heart rate (and the beat gaps behind live HRV) is truly live. Breathing, SpO₂, RHR, HRV and
/// skin temperature come from your last sleep, exactly like in the WHOOP app.
struct HealthMonitorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = model.healthState
        VStack(spacing: 0) {
            ZStack {
                Text("HEALTH MONITOR")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("closeMonitor")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(spacing: 14) {
                    ConnectionBar()
                    LiveHeartPanel()
                    MetricGrid(metrics: state.metrics)
                    BandMemoryRow()
                    Text(state.monitor.isDone
                         ? "Tiles show last night against your usual range. Outside it isn't a diagnosis, just worth noticing."
                         : "\(state.monitor.text) recorded. These numbers are from last night. Whether they're normal for you shows after \(state.monitor.leftText).")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// "CONNECTED ✓" bar, like WHOOP's.
private struct ConnectionBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let connection = model.band.status.connection
        let isOn = connection == .connected
        HStack(spacing: 14) {
            Image(systemName: "applewatch.side.right")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(Theme.mist)
            Text(isOn ? "CONNECTED" : label(connection))
                .font(.umbraWide(14))
                .tracking(1.4)
                .foregroundStyle(Theme.paper)
            Spacer()
            Image(systemName: isOn ? "checkmark" : "antenna.radiowaves.left.and.right.slash")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isOn ? Theme.connected : Theme.amber)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("monitorConnection")
    }

    private func label(_ connection: BandStatus.Connection) -> String {
        switch connection {
        case .searching: return "SEARCHING"
        case .connecting: return "CONNECTING"
        case .bluetoothOff: return "BLUETOOTH OFF"
        default: return "NOT CONNECTED"
        }
    }
}

/// The big live number, its zone, a moving line of the last two minutes, and live HRV.
private struct LiveHeartPanel: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        // Re-draw every second, so "updated 3 s ago" and the line keep moving even between readings.
        TimelineView(.periodic(from: .now, by: AppModel.isUITesting ? 3600 : 1)) { context in
            let band = model.band
            let now = context.date
            let last = band.recentLive.last
            let age = last.map { now.timeIntervalSince($0.time) }
            let isLive = band.status.connection == .connected && (age ?? .infinity) < 10
            let bpm = isLive ? last?.bpm : nil
            let maxHR = model.profile.maxHeartRate(on: now, calendar: model.calendar)
            let zone = bpm.map { LiveZone.zone(bpm: Double($0), maxHeartRate: maxHR) } ?? 0

            VStack(alignment: .leading, spacing: 14) {
                Text("HEART RATE")
                    .font(.umbraWide(15))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)

                HStack(alignment: .bottom, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(isLive ? Theme.accent : Theme.mist)
                            .symbolEffect(.pulse, isActive: isLive && !AppModel.isUITesting)
                        Text(bpm.map(String.init) ?? "--")
                            .font(.umbraNumber(52))
                            .foregroundStyle(Theme.paper)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: bpm)
                        Text("BPM").umbraLabelStyle()
                    }
                    LiveLine(points: band.recentLive, now: now)
                        .frame(height: 96)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Zone \(zone)")
                        .font(.umbraWide(16, .medium))
                        .foregroundStyle(Theme.paper)
                    HStack(spacing: 5) {
                        ForEach(1...5, id: \.self) { index in
                            Capsule()
                                .fill(index <= zone ? Theme.accent : Theme.hairline)
                                .frame(width: 34, height: 4)
                        }
                    }
                }

                RowDivider()

                HStack(spacing: 18) {
                    LiveFact(title: "UPDATED", value: age.map { isLive ? ($0 < 1.5 ? "now" : "\(Int($0)) s ago") : "--" } ?? "--")
                    LiveFact(title: "LIVE HRV", value: LiveZone.rmssd(band.recentGaps).map { "\(Int($0.rounded())) ms" } ?? "--")
                    LiveFact(title: "SOURCE", value: isLive ? (band.liveSource ?? "--") : "--")
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("liveHeartRate")
        }
    }
}

private struct LiveFact: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).umbraLabelStyle()
            Text(value)
                .font(.umbraNumber(15))
                .foregroundStyle(Theme.paper)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The last two minutes of heart rate, drawn as one smooth line ending at "now".
private struct LiveLine: View {
    let points: [BandManager.LivePoint]
    let now: Date

    var body: some View {
        Canvas { context, size in
            guard points.count > 1 else {
                var flat = Path()
                flat.move(to: CGPoint(x: 0, y: size.height / 2))
                flat.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(flat, with: .color(Theme.hairline), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                return
            }
            let values = points.map(\.bpm)
            let low = Double((values.min() ?? 50) - 5)
            let high = Double((values.max() ?? 100) + 5)
            let window: TimeInterval = 120
            func position(_ point: BandManager.LivePoint) -> CGPoint {
                let x = size.width * CGFloat(1 - min(window, now.timeIntervalSince(point.time)) / window)
                let y = size.height * CGFloat(1 - (Double(point.bpm) - low) / max(1, high - low))
                return CGPoint(x: x, y: y)
            }
            var line = Path()
            line.move(to: position(points[0]))
            for point in points.dropFirst() { line.addLine(to: position(point)) }
            context.stroke(line, with: .color(Theme.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let last = points.last {
                let dot = position(last)
                context.fill(Path(ellipseIn: CGRect(x: dot.x - 4, y: dot.y - 4, width: 8, height: 8)), with: .color(Theme.paper))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Last night's five numbers as tiles: name, big value, and a range chip.
private struct MetricGrid: View {
    let metrics: [HealthState.Metric]

    var body: some View {
        // Not lazy: all five tiles exist at once (two per row, the last one alone on the left).
        VStack(spacing: 12) {
            ForEach(Array(stride(from: 0, to: metrics.count, by: 2)), id: \.self) { start in
                HStack(alignment: .top, spacing: 12) {
                    MetricTile(metric: metrics[start])
                    if start + 1 < metrics.count {
                        MetricTile(metric: metrics[start + 1])
                    } else {
                        Color.clear.frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

private struct MetricTile: View {
    let metric: HealthState.Metric

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: MetricLook.icon(metric.title))
                    .font(.system(size: 16, weight: .light))
                    .foregroundStyle(Theme.mist)
                Text(metric.name.uppercased())
                    .font(.umbraWide(11))
                    .tracking(1)
                    .foregroundStyle(Theme.mist)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(metric.value)
                    .font(.umbraNumber(34))
                    .foregroundStyle(Theme.paper)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(metric.unit)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.paper)
            }
            HStack(spacing: 6) {
                Image(systemName: chipIcon)
                    .font(.system(size: 11, weight: .bold))
                Text(chipText)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(chipColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(chipColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("metric-\(metric.title)")
    }

    private var chipText: String {
        switch metric.status {
        case .calibrating, .noReading, .unavailable: return metric.range.lowercased()
        case .inRange: return metric.range.replacingOccurrences(of: "Usually ", with: "within ")
        case .high: return "higher than usual"
        case .low: return "lower than usual"
        }
    }

    private var chipIcon: String {
        switch metric.status {
        case .calibrating: return "hourglass"
        case .noReading, .unavailable: return "minus"
        case .inRange: return "checkmark"
        case .high: return "arrow.up"
        case .low: return "arrow.down"
        }
    }

    private var chipColor: Color {
        switch metric.status {
        case .calibrating, .noReading, .unavailable: return Theme.mist
        case .inRange: return Theme.connected
        case .high, .low: return Theme.amber
        }
    }
}

/// Whether the band hands over its memory (sleep while the phone was away), and when it last did.
private struct BandMemoryRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let band = model.band
        HStack(spacing: 14) {
            Image(systemName: band.isDownloadingHistory ? "arrow.down.circle" : "memorychip")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(band.historyAccess == .available ? Theme.connected : Theme.mist)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text("Band memory")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                Text(band.isDownloadingHistory
                     ? "Downloading… \(band.historyReadings) readings"
                     : band.historyAccess.label + (band.status.lastSync.map { " · last data \($0.formatted(date: .omitted, time: .shortened))" } ?? ""))
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
            }
            Spacer()
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("bandMemoryRow")
    }
}
