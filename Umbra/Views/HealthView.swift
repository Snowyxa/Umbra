import SwiftUI
import UmbraKit

/// The Health tab: heart rate, how far calibration is, the Health Monitor and the Stress Monitor.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @State private var showMonitor = false
    @State private var detail: MetricDetail?

    var body: some View {
        let state = model.healthState

        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    Text("HEALTH")
                        .font(.umbraWide(14))
                        .tracking(1.6)
                        .foregroundStyle(Theme.paper)
                        .padding(.top, 14)

                    HeartVortex(state: state)

                    if !state.umbraAge.isDone {
                        CalibrationCard(calibration: state.umbraAge)
                    }

                    Button { showMonitor = true } label: {
                        HealthMonitorCard(state: state)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("healthMonitorCard")

                    Button { detail = .stress } label: { StressMonitorCard(stress: state.stress) }
                        .buttonStyle(.plain)

                    Button { detail = .trends } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "chart.bar.xaxis")
                                .font(.system(size: 17))
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("TRENDS").umbraLabelStyle()
                                Text("Recovery, HRV, sleep and strain over 7 or 30 days")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Theme.paper)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.mist)
                        }
                        .umbraCard()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("trendsCard")

                    if model.settings.kitchenEnabled {
                        MealsCard()
                    }

                    if state.isDemo {
                        Text("DEMO DATA")
                            .umbraLabelStyle()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
                    }

                    Text("Umbra · not medical advice")
                        .font(.caption2)
                        .foregroundStyle(Theme.mist.opacity(0.6))
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showMonitor) {
                HealthMonitorDetail()
            }
            .fullScreenCover(item: $detail) { metric in
                MetricDetailView(metric: metric)
            }
        }
    }
}

/// The page's eye-catcher: a vortex of dots spinning around your live heart rate.
/// Inner dots turn faster than outer ones, so the arms slowly wind up like a galaxy, and the whole
/// swirl gives a small push on every heartbeat. It spins with your heart rate when the band is live
/// and drifts slowly when it isn't.
private struct HeartVortex: View {
    let state: HealthState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var bpm: Double? { state.isLive ? Double(state.heartRate) : nil }

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || AppModel.isUITesting)) { timeline in
                    Canvas { context, size in
                        Self.draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate,
                                  bpm: bpm, live: state.isLive)
                    }
                }
                VStack(spacing: 2) {
                    Text(state.isLive ? state.heartRate : "--")
                        .font(.umbraNumber(56))
                        .foregroundStyle(Theme.paper)
                        .contentTransition(.numericText())
                    Text("BPM")
                        .font(.umbraWide(12))
                        .tracking(2)
                        .foregroundStyle(Theme.mist)
                }
            }
            .frame(width: 310, height: 310)
            .frame(maxWidth: .infinity)

            Text(state.isLive ? "Live from your band" : "Connect your band to see it live")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.isLive ? "Heart rate \(state.heartRate) beats per minute" : "Heart rate not live")
        .accessibilityIdentifier("heartRateCard")
    }

    /// 3 spiral arms of dots plus loose dust, all seeded, so the picture is the same every time.
    private static let dots: [(r: Double, angle: Double, size: Double, shade: Double)] = {
        var generator = SplitMix(seed: 7)
        return (0..<420).map { index in
            let arm = Double(index % 3) * (2 * .pi / 3)
            let r = 0.16 + 0.84 * generator.next().squareRoot()   // 0.16 … 1 of the radius, evenly spread
            let spread = (generator.next() - 0.5) * (index % 6 == 0 ? 1.4 : 0.35)
            let angle = arm + r * 4.2 + spread                      // the arms curl outwards
            return (r, angle, 0.8 + 2.0 * generator.next(), generator.next())
        }
    }()

    private static func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, bpm: Double?, live: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2
        let beatsPerSecond = (bpm ?? 55) / 60
        // Faster with a higher heart rate; a slow drift when the band isn't live.
        let speed = live ? 0.15 + 0.22 * min(beatsPerSecond, 3) : 0.1
        // A soft push outwards right after each beat, fading before the next one.
        let phase = (time * beatsPerSecond).truncatingRemainder(dividingBy: 1)
        let pulse = live ? exp(-phase * 6) * 0.035 : 0
        // The arms wind up and unwind a little (bounded), so the spiral never smears into rings.
        let twist = 0.5 * sin(time * 0.35)
        for dot in dots {
            let angle = dot.angle + time * speed + twist * (1 - dot.r)
            let r = radius * dot.r * (1 + pulse * (1.2 - dot.r)) * 0.94
            let x = center.x + cos(angle) * r
            let y = center.y + sin(angle) * r
            // Brightest halfway out, fading at the hole in the middle and at the edge.
            let glow = sin(.pi * min(1, (dot.r - 0.14) / 0.86))
            let alpha = (0.15 + 0.85 * glow) * (live ? 1 : 0.6)
            let d = dot.size * (0.6 + 0.6 * glow)
            let color = dot.shade > 0.75 ? Theme.paper : Theme.accent
            context.fill(Path(ellipseIn: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)),
                         with: .color(color.opacity(alpha)))
        }
    }
}

/// Tiny seeded random numbers (0 ..< 1), so the vortex looks the same every time.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        z ^= z >> 31
        return Double(z >> 11) / Double(1 << 53)
    }
}

/// Calibrating: a softly glowing ring that fills as Umbra learns you, and one pixel per night.
private struct CalibrationCard: View {
    let calibration: HealthState.Calibration

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                CalibrationRing(progress: calibration.progress)
                    .frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 6) {
                    Text("CALIBRATING")
                        .font(.umbraWide(13))
                        .tracking(1.6)
                        .foregroundStyle(Theme.accent)
                    Text("\(calibration.nightsLeft) more \(calibration.nightsLeft == 1 ? "day" : "days") to learn your normal and unlock Umbra Age.")
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.paper)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            PixelNights(recorded: calibration.nightsRecorded, needed: calibration.nightsNeeded)
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calibrationCard")
    }
}

/// The ring: a dim track, the filled part in blue, a light that slowly circles and a breathing glow.
private struct CalibrationRing: View {
    let progress: Double

    var body: some View {
        // Paused in UI tests: a never-ending animation makes every tap wait for the screen to settle.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: AppModel.isUITesting)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let breathe = 0.5 + 0.5 * sin(t * 1.4)
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.10 + 0.10 * breathe))
                    .blur(radius: 14)
                Circle()
                    .stroke(Theme.hairline, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: Theme.accent.opacity(0.4 + 0.4 * breathe), radius: 6)
                Circle()
                    .trim(from: 0, to: 0.12)
                    .stroke(AngularGradient(colors: [Theme.paper.opacity(0), Theme.paper.opacity(0.8)], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(43)),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.radians(t * 0.9))
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.umbraNumber(18))
                    .foregroundStyle(Theme.paper)
            }
        }
    }
}

/// One square per night: lit when recorded, the next one blinking like a pixel cursor.
private struct PixelNights: View {
    let recorded: Int
    let needed: Int

    var body: some View {
        TimelineView(AppModel.isUITesting ? .periodic(from: .distantPast, by: 3600) : .periodic(from: .now, by: 0.5)) { timeline in
            let blinkOn = Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            HStack(spacing: 4) {
                ForEach(0..<max(needed, 1), id: \.self) { index in
                    Rectangle()
                        .fill(color(index, blinkOn: blinkOn))
                        .frame(height: 8)
                        .shadow(color: index < recorded ? Theme.accent.opacity(0.6) : .clear, radius: 3)
                }
            }
        }
        .accessibilityLabel("\(recorded) of \(needed) nights recorded")
    }

    private func color(_ index: Int, blinkOn: Bool) -> Color {
        if index < recorded { return Theme.accent }
        if index == recorded { return blinkOn ? Theme.accent.opacity(0.55) : Theme.hairline }
        return Theme.hairline
    }
}

struct ProgressBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hairline)
                Capsule().fill(color).frame(width: max(6, proxy.size.width * fraction))
            }
        }
        .frame(height: 6)
    }
}

private struct HealthMonitorCard: View {
    let state: HealthState

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("HEALTH MONITOR")
                    .font(.umbraWide(13))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.mist)
            }

            HStack(spacing: 0) {
                ForEach(Array(state.metrics.enumerated()), id: \.element.id) { index, metric in
                    if index > 0 {
                        Rectangle().fill(Theme.hairline).frame(width: 1, height: 64)
                    }
                    VStack(spacing: 6) {
                        Image(systemName: MetricLook.icon(metric.title))
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(MetricLook.color(metric.status))
                            .frame(height: 24)
                        Text(metric.title)
                            .font(.umbraWide(10))
                            .tracking(0.8)
                            .foregroundStyle(Theme.mist)
                        Text(metric.value)
                            .font(.umbraNumber(15))
                            .foregroundStyle(Theme.paper)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            if state.monitor.isDone {
                HStack(spacing: 8) {
                    Circle().fill(state.metrics.contains(where: { $0.status == .high || $0.status == .low }) ? Theme.amber : Theme.jade)
                        .frame(width: 8, height: 8)
                    Text(state.monitorSummary)
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(Theme.paper)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Wear your band to sleep for \(state.monitor.nightsLeft) more \(state.monitor.nightsLeft == 1 ? "night" : "nights") to unlock.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                    ProgressBar(fraction: state.monitor.progress, color: Theme.accent)
                }
            }
        }
        .umbraCard()
    }
}

/// Icons and colours for the five Health Monitor numbers.
enum MetricLook {
    static func icon(_ title: String) -> String {
        switch title {
        case "RESP": return "lungs"
        case "SPO₂": return "drop"
        case "RHR": return "heart"
        case "HRV": return "waveform.path.ecg"
        default: return "thermometer.medium"
        }
    }

    static func color(_ status: HealthState.MetricStatus) -> Color {
        switch status {
        case .calibrating: return Theme.mist
        case .inRange: return Theme.paper
        case .high, .low: return Theme.amber
        }
    }

    static func word(_ status: HealthState.MetricStatus) -> String {
        switch status {
        case .calibrating: return "Calibrating"
        case .inRange: return "Within range"
        case .high: return "Higher than usual"
        case .low: return "Lower than usual"
        }
    }
}

private struct StressMonitorCard: View {
    let stress: HealthState.Stress

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("STRESS MONITOR")
                .font(.umbraWide(13))
                .tracking(1.6)
                .foregroundStyle(Theme.paper)
            HStack(spacing: 14) {
                Text(stress.value)
                    .font(.umbraNumber(20))
                    .foregroundStyle(stress.score.map(Theme.stress) ?? Theme.mist)
                    .frame(width: 58, height: 48)
                    .background(Theme.cardRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(stress.level.uppercased())
                        .font(.umbraWide(14))
                        .tracking(1.2)
                        .foregroundStyle(stress.score.map(Theme.stress) ?? Theme.mist)
                    Text(stress.time)
                        .font(.umbraNumber(15))
                        .foregroundStyle(Theme.paper)
                }
                Spacer()
            }
            Text("0 to 3, from your heart rate and HRV through the day.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stressMonitorCard")
    }
}

/// The five numbers explained, with your usual range.
private struct HealthMonitorDetail: View {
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
                VStack(alignment: .leading, spacing: 0) {
                    Text(state.monitor.isDone
                         ? "Last night compared with your usual range. A number outside it isn't a diagnosis, just worth noticing."
                         : "Umbra learns what's normal for you over your first \(HealthState.monitorNights) nights.")
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.mist)
                        .padding(.top, 24)
                        .padding(.bottom, 20)

                    ForEach(state.metrics) { metric in
                        HStack(spacing: 16) {
                            Image(systemName: MetricLook.icon(metric.title))
                                .font(.system(size: 22, weight: .light))
                                .foregroundStyle(MetricLook.color(metric.status))
                                .frame(width: 30)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(metric.name)
                                    .font(.umbraWide(15, .semibold))
                                    .foregroundStyle(Theme.paper)
                                Text(metric.status == .calibrating ? "Calibrating" : metric.range)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.mist)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                HStack(alignment: .firstTextBaseline, spacing: 3) {
                                    Text(metric.value).font(.umbraNumber(22)).foregroundStyle(Theme.paper)
                                    Text(metric.unit).font(.caption).foregroundStyle(Theme.mist)
                                }
                                Text(MetricLook.word(metric.status))
                                    .font(.caption)
                                    .foregroundStyle(MetricLook.color(metric.status))
                            }
                        }
                        .padding(.vertical, 16)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("metric-\(metric.title)")
                        RowDivider()
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// What you ate today, from "I ate this" in Kitchen. Small on purpose.
private struct MealsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let meals = model.kitchen.meals(on: Date())

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MEALS TODAY")
                    .umbraLabelStyle()
                Spacer()
                Image(systemName: "fork.knife")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.accent)
            }
            if meals.isEmpty {
                Text("Tap I ate this on a recipe in Kitchen.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }
            ForEach(meals) { meal in
                HStack(spacing: 12) {
                    Text(meal.title)
                        .font(.umbraWide(15, .semibold))
                        .foregroundStyle(Theme.paper)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text(meal.eatenAt.formatted(date: .omitted, time: .shortened))
                        .font(.umbraNumber(14))
                        .foregroundStyle(Theme.mist)
                }
                .contextMenu {
                    Button(role: .destructive) { model.kitchen.removeMeal(meal) } label: {
                        Label("Remove", systemImage: "trash")
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("meal-\(meal.title)")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityIdentifier("mealsCard")
    }
}
