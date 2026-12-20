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

/// The page's eye-catcher: a 3D cloud of dots around Umbra Age, like WHOOP's Healthspan.
/// Two shapes (Profile → Appearance): a spiral galaxy sloped towards you, or a stellarator,
/// the twisted ring of a fusion reactor, with dots flowing along its field lines.
/// Real perspective: near dots are bigger and brighter, far dots small and dim, drawn back to front.
/// The motion is one steady, smooth flow (no beat pulse); heart rate lives in the Health Monitor.
private struct HeartVortex: View {
    let state: HealthState
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var age: HealthState.Calibration { state.umbraAge }

    var body: some View {
        let style = model.settings.vortexStyle
        let tilt = model.settings.vortexTilt * .pi / 180
        VStack(spacing: 14) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 60, paused: reduceMotion || AppModel.isUITesting)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        switch style {
                        case .galaxy: Self.drawGalaxy(in: &context, size: size, time: time, tilt: tilt, live: state.isLive)
                        case .stellarator: Self.drawStellarator(in: &context, size: size, time: time, tilt: tilt, live: state.isLive)
                        }
                    }
                }
                // A soft dark pool behind the words (no edge), so they always read over the dots.
                Ellipse()
                    .fill(RadialGradient(colors: [Theme.ink.opacity(0.92), Theme.ink.opacity(0.6), Theme.ink.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: 110))
                    .frame(width: 240, height: 140)
                    .allowsHitTesting(false)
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
                .shadow(color: Theme.ink, radius: 6)
            }
            .frame(width: 330, height: 300)
            .frame(maxWidth: .infinity)

            Text(state.isLive ? "Live from your band" : "Connect your band to bring it to life")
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
    /// One steady spin, about 10% faster than the old resting speed. Never changes, so it never jumps.
    private static let spin = 0.31
    /// The slope you set (Profile → Settings → Appearance), with a very slow, small sway.
    private static func sway(_ tilt: Double, _ time: TimeInterval) -> Double { tilt + 0.03 * sin(time * 0.12) }

    /// Dots right behind the words fade, so the middle stays clear.
    private static func clearing(_ point: CGPoint, _ center: CGPoint) -> Double {
        let dx = (point.x - center.x) / 105, dy = (point.y - center.y) / 52
        let d = (dx * dx + dy * dy).squareRoot()
        return min(1, max(0.08, (d - 0.55) / 0.6))
    }

    /// Point (x, y on the floor plane, z up) → screen point and depth (+ = nearer).
    private static func project(x: Double, y: Double, z: Double, tilt: Double, center: CGPoint, radius: Double) -> (CGPoint, Double, Double) {
        let screenY = y * cos(tilt) - z * sin(tilt)
        let depth = y * sin(tilt) + z * cos(tilt)
        let scale = camera / (camera - depth)
        return (CGPoint(x: center.x + x * scale * radius, y: center.y + screenY * scale * radius), depth, scale)
    }

    private struct Projected {
        var point: CGPoint, depth: Double, scale: Double, size: Double, glow: Double, shade: Double
    }

    /// Draws dots far to near. `glow` 0…1 sets brightness and size.
    private static func paint(_ items: inout [Projected], in context: inout GraphicsContext, center: CGPoint, live: Bool) {
        items.sort { $0.depth < $1.depth }
        for item in items {
            let clear = clearing(item.point, center)
            let nearness = min(1, max(0, (item.depth + 1) / 2))   // 0 far … 1 near
            let alpha = (0.12 + 0.88 * item.glow) * (0.35 + 0.65 * nearness) * (live ? 1 : 0.6) * clear
            let d = item.size * (0.6 + 0.6 * item.glow) * item.scale
            let color = item.shade > 0.75 ? Theme.paper : Theme.accent
            context.fill(Path(ellipseIn: CGRect(x: item.point.x - d / 2, y: item.point.y - d / 2, width: d, height: d)),
                         with: .color(color.opacity(min(1, alpha))))
        }
    }

    private static func drawGalaxy(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, tilt: Double, live: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height * 1.6) / 2 * 0.8
        let slope = sway(tilt, time)
        var items: [Projected] = []
        items.reserveCapacity(dots.count)
        for dot in dots {
            // The whole disc turns as one at a constant speed, so the arms keep their shape.
            let angle = dot.angle + time * spin
            let (point, depth, scale) = project(x: cos(angle) * dot.r, y: sin(angle) * dot.r, z: dot.height,
                                                tilt: slope, center: center, radius: radius)
            // Brightest halfway out, fading at the hole in the middle and at the rim.
            let glow = sin(.pi * min(1, (dot.r - 0.1) / 0.9))
            items.append(Projected(point: point, depth: depth, scale: scale, size: dot.size, glow: glow, shade: dot.shade))
        }
        paint(&items, in: &context, center: center, live: live)
    }

    /// Each dot rides a field line: `phi` around the ring, `theta` around the tube.
    private struct FieldDot {
        var phi: Double, theta: Double, depthIn: Double, size: Double, shade: Double
    }

    private static let fieldDots: [FieldDot] = {
        var generator = SplitMix(seed: 11)
        return (0..<620).map { _ in
            FieldDot(phi: generator.next() * 2 * .pi, theta: generator.next() * 2 * .pi,
                     depthIn: 0.55 + 0.45 * generator.next().squareRoot(),
                     size: 0.8 + 2.0 * generator.next(), shade: generator.next())
        }
    }()

    /// Five field periods, like Wendelstein 7-X: the ring wobbles in and out and up and down,
    /// and its bean-shaped cross-section turns as you go around.
    private static let periods = 5.0
    /// How far a field line turns around the tube per trip around the ring (the "twist").
    private static let iota = 0.9

    private static func drawStellarator(in context: inout GraphicsContext, size: CGSize, time: TimeInterval, tilt: Double, live: Bool) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height * 1.6) / 2 * 0.7
        let slope = sway(tilt, time)
        let flow = time * spin * 0.9        // along the ring, steady
        var items: [Projected] = []
        items.reserveCapacity(fieldDots.count)
        for dot in fieldDots {
            let phi = dot.phi + flow
            // Following the field line: going around the ring also turns you around the tube.
            let theta = dot.theta + iota * flow * 2
            let n = periods * phi
            let major = 0.86 + 0.07 * cos(n)                   // wider ring: more room for the words                    // ring radius wobbles 5 times
            let lift = 0.1 * sin(n)                             // and rises and dips
            // The cross-section: an ellipse that rotates half a turn per period.
            let turn = n / 2
            let a = 0.2 * dot.depthIn, b = 0.11 * dot.depthIn
            let u = a * cos(theta), v = b * sin(theta)
            let radial = u * cos(turn) - v * sin(turn)
            let vertical = u * sin(turn) + v * cos(turn)
            let ringR = major + radial
            let (point, depth, scale) = project(x: cos(phi) * ringR, y: sin(phi) * ringR, z: lift + vertical,
                                                tilt: slope, center: center, radius: radius)
            // Outer edge of the plasma tube glows brightest.
            let glow = 0.35 + 0.65 * dot.depthIn * dot.depthIn
            items.append(Projected(point: point, depth: depth, scale: scale, size: dot.size, glow: glow, shade: dot.shade))
        }
        paint(&items, in: &context, center: center, live: live)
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
