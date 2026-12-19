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

/// The page's eye-catcher: a 3D vortex of dots around Umbra Age, like WHOOP's Healthspan.
/// The galaxy is tilted towards you with real perspective: near dots are bigger and brighter,
/// far dots small and dim, drawn back to front. It beats with your heart: every beat sends a ring
/// of light out from the middle that fades and starts again on the next beat. Heart rate itself
/// is not shown here; it lives in the Health Monitor.
private struct HeartVortex: View {
    let state: HealthState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var bpm: Double? { state.isLive ? Double(state.heartRate) : nil }
    private var age: HealthState.Calibration { state.umbraAge }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || AppModel.isUITesting)) { timeline in
                    Canvas { context, size in
                        Self.draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate,
                                  bpm: bpm, live: state.isLive)
                    }
                }
                VStack(spacing: 4) {
                    Text("UMBRA AGE")
                        .font(.umbraWide(11))
                        .tracking(2)
                        .foregroundStyle(Theme.mist)
                    Text(age.isDone ? "Ready soon" : "Calculating")
                        .font(.umbraWide(24, .semibold))
                        .foregroundStyle(Theme.paper)
                    Text(age.isDone ? "Your normal is learned" : "\(age.nightsRecorded) of \(age.nightsNeeded) days")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                        .contentTransition(.numericText())
                }
            }
            .frame(width: 330, height: 300)
            .frame(maxWidth: .infinity)

            Text(state.isLive ? "Beating with your heart" : "Connect your band to bring it to life")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(age.isDone ? "Umbra Age: your normal is learned" : "Umbra Age: calculating, \(age.nightsRecorded) of \(age.nightsNeeded) days")
        .accessibilityIdentifier("heartRateCard")
    }

    private struct Dot {
        var r: Double, angle: Double, height: Double, size: Double, shade: Double
    }

    /// 3 spiral arms plus loose dust, seeded so the picture is the same every time.
    /// The disc is thicker near the middle, like a real galaxy's bulge.
    private static let dots: [Dot] = {
        var generator = SplitMix(seed: 7)
        return (0..<520).map { index in
            let arm = Double(index % 3) * (2 * .pi / 3)
            let r = 0.12 + 0.88 * generator.next().squareRoot()
            let spread = (generator.next() - 0.5) * (index % 6 == 0 ? 1.4 : 0.35)
            let height = (generator.next() - 0.5) * 0.28 * (1.1 - r)
            return Dot(r: r, angle: arm + r * 4.2 + spread, height: height,
                       size: 0.9 + 2.2 * generator.next(), shade: generator.next())
        }
    }()

    /// Viewer distance in radii: smaller = stronger perspective.
    private static let camera = 2.8

    /// Disc point (x, y on the disc, z up out of it) → screen point and depth (+ = nearer).
    private static func project(x: Double, y: Double, z: Double, tilt: Double, center: CGPoint, radius: Double) -> (CGPoint, Double, Double) {
        let screenY = y * cos(tilt) - z * sin(tilt)
        let depth = y * sin(tilt) + z * cos(tilt)
        let scale = camera / (camera - depth)
        return (CGPoint(x: center.x + x * scale * radius, y: center.y + screenY * scale * radius), depth, scale)
    }

    private static func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, bpm: Double?, live: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height * 1.4) / 2 * 0.78
        let beatsPerSecond = (bpm ?? 55) / 60
        let speed = live ? 0.12 + 0.18 * min(beatsPerSecond, 3) : 0.08
        // 0 right on a beat, rising to 1 just before the next one.
        let phase = live ? (time * beatsPerSecond).truncatingRemainder(dividingBy: 1) : 0.5
        let kick = live ? exp(-phase * 7) : 0
        // Tilted about 62° towards you, rocking gently so the depth reads.
        let tilt = 1.08 + 0.08 * sin(time * 0.23)
        let twist = 0.5 * sin(time * 0.35)

        // The heartbeat ring: starts in the middle on each beat, travels out, fades, resets.
        if live {
            let ringR = 0.15 + 0.9 * phase
            var ring = Path()
            for step in 0...72 {
                let a = Double(step) / 72 * 2 * .pi
                let (point, _, _) = project(x: cos(a) * ringR, y: sin(a) * ringR, z: 0, tilt: tilt, center: center, radius: radius)
                if step == 0 { ring.move(to: point) } else { ring.addLine(to: point) }
            }
            context.stroke(ring, with: .color(Theme.accent.opacity(0.45 * (1 - phase))), lineWidth: 1.2)
        }

        var projected: [(CGPoint, Double, Double, Dot)] = []
        projected.reserveCapacity(dots.count)
        for dot in dots {
            let angle = dot.angle + time * speed + twist * (1 - dot.r)
            // Each beat gives the swirl a small push outwards and lifts the bulge.
            let r = dot.r * (1 + kick * 0.04 * (1.2 - dot.r))
            let z = dot.height * (1 + kick * 0.5)
            let (point, depth, scale) = project(x: cos(angle) * r, y: sin(angle) * r, z: z, tilt: tilt, center: center, radius: radius)
            projected.append((point, depth, scale, dot))
        }
        projected.sort { $0.1 < $1.1 }   // far first, near on top

        for (point, depth, scale, dot) in projected {
            // Brightest halfway out, fading at the hole in the middle and at the rim.
            let glow = sin(.pi * min(1, (dot.r - 0.1) / 0.9))
            let nearness = (depth + 1) / 2   // 0 far … 1 near
            let alpha = (0.12 + 0.88 * glow) * (0.35 + 0.65 * nearness) * (live ? 1 : 0.6) * (1 + 0.3 * kick)
            let d = dot.size * (0.6 + 0.6 * glow) * scale
            let color = dot.shade > 0.75 ? Theme.paper : Theme.accent
            context.fill(Path(ellipseIn: CGRect(x: point.x - d / 2, y: point.y - d / 2, width: d, height: d)),
                         with: .color(color.opacity(min(1, alpha))))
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

                    // Live heart rate lives here now, like WHOOP's Health Monitor.
                    HStack(spacing: 16) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 22, weight: .light))
                            .foregroundStyle(state.isLive ? Theme.accent : Theme.mist)
                            .symbolEffect(.pulse, isActive: state.isLive && !AppModel.isUITesting)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Heart rate")
                                .font(.umbraWide(15, .semibold))
                                .foregroundStyle(Theme.paper)
                            Text(state.isLive ? "Live from your band" : "Band not connected")
                                .font(.footnote)
                                .foregroundStyle(Theme.mist)
                        }
                        Spacer()
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(state.isLive ? state.heartRate : "--")
                                .font(.umbraNumber(22))
                                .foregroundStyle(Theme.paper)
                                .contentTransition(.numericText())
                            Text("bpm").font(.caption).foregroundStyle(Theme.mist)
                        }
                    }
                    .padding(.vertical, 16)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("liveHeartRate")
                    RowDivider()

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
