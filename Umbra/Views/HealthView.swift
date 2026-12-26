import SwiftUI
import UmbraKit

/// The Health tab: Umbra Age, how far calibration is, the Health Monitor and the Stress Monitor.
struct HealthView: View {
    @Environment(AppModel.self) private var model
    @State private var showMonitor = false
    @State private var detail: MetricDetail?
    @State private var showBody = false
    @State private var showCardio = false
    @State private var showCycle = false

    var body: some View {
        let state = model.healthState
        let result = model.umbraAge
        let cardio = model.cardioPlan
        // Only while this page can really be seen: not on another tab, and not under a page or the Coach.
        // Still in UI tests: a never-ending animation makes every tap wait for the screen to settle.
        let moves = !AppModel.isUITesting && model.visibleTab == .health && !model.coachOpen
            && !showMonitor && !showCardio && !showBody && !showCycle && detail == nil

        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    Text("HEALTH")
                        .font(.umbraWide(14))
                        .tracking(1.6)
                        .foregroundStyle(Theme.paper)
                        .padding(.top, 14)

                    AgeVortex(age: state.umbraAge, result: result, moves: moves)

                    if let result {
                        UmbraAgeCard(result: result, pace: model.paceOfAging)
                    } else if !state.umbraAge.isDone {
                        CalibrationCard(calibration: state.umbraAge, moves: moves)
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
                                Text("Recovery, HRV, sleep and strain, up to 6 months")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Theme.paper)
                            }
                            Spacer()
                            Chevron()
                        }
                        .umbraCard()
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("trendsCard")

                    if model.settings.cycleEnabled {
                        Button { showCycle = true } label: { CycleCard() }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("cycleCard")
                    }

                    // A plain row: the number, and behind it how to raise it.
                    Button { showCardio = true } label: {
                        TrainingRow(symbol: "lungs", title: "VO₂ max",
                                    detail: cardio.value.map { "\($0) · how to raise it" }
                                        ?? "Calibrating: \(cardio.calibration.text) · how to raise it",
                                    done: false)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("vo2max")

                    Button { showBody = true } label: { BodyTrendCard() }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("bodyCard")

                    Text("Umbra · not medical advice")
                        .font(.caption2)
                        .foregroundStyle(Theme.mist.opacity(0.6))
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)   // Clear of the floating bar, like Training.
            }
            .scrollIndicators(.hidden)
            .hidesBarOnScroll()
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.tabReselected[.health]) {
                showMonitor = false
                showCardio = false
            }
            .navigationDestination(isPresented: $showMonitor) {
                HealthMonitorView()
            }
            .navigationDestination(isPresented: $showCardio) {
                CardioView().toolbar(.hidden, for: .navigationBar)
            }
            .fullScreenCover(item: $detail) { metric in
                MetricDetailView(metric: metric)
            }
            .fullScreenCover(isPresented: $showBody) { BodyTrendView() }
            .fullScreenCover(isPresented: $showCycle) { CycleView() }
        }
    }
}

/// The page's eye-catcher around Umbra Age, like WHOOP's Healthspan: four designs (Profile → Appearance, see `Vortex`).
/// The orb and the year rings change shape and colour once your age is known.
/// It moves by itself and follows nothing: heart rate lives in the Health Monitor.
private struct AgeVortex: View {
    let age: HealthState.Calibration
    let result: UmbraAge.Result?
    let moves: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Scrolled out of sight it stands still: drawing 30 times a second for nobody costs battery.
    @State private var isOnScreen = true
    /// The change to "your age is known" plays once, the first time you see it.
    @AppStorage("umbra.ageRevealed") private var isRevealed = false
    @State private var revealStart: Date?

    static func differenceText(_ years: Double) -> String {
        let rounded = (abs(years) * 10).rounded() / 10
        if rounded < 0.1 { return "the same as your age" }
        return String(format: "%.1f years %@", rounded, years < 0 ? "younger" : "older")
    }

    var body: some View {
        let style = model.settings.vortexStyle
        let changes = style == .orb || style == .rings
        let tilt = model.settings.vortexTilt * .pi / 180
        let look = AgeLook(result: result, calibration: age)
        let isStill = reduceMotion || !moves
        let waits = changes && result != nil && !isRevealed && !reduceMotion && !AppModel.isUITesting
        let start = revealStart
        let paint = VortexPaint(from: Theme.accent, to: changes ? Self.color(look.verdict) : Theme.accent, bright: Theme.paper)
        ZStack {
            TimelineView(.animation(minimumInterval: PowerSaver.interval(perSecond: 30), paused: isStill || !isOnScreen)) { timeline in
                let now = timeline.date
                // Worked out and painted away from the screen's own thread, so scrolling never waits for it.
                Canvas(rendersAsynchronously: true) { context, size in
                    let since = waits ? start.map { now.timeIntervalSince($0) } ?? 0 : nil
                    let frame = Vortex.frame(style, width: size.width, height: size.height, time: now.timeIntervalSinceReferenceDate,
                                             tilt: tilt, look: look, formed: look.formed(sinceReveal: since))
                    paint.draw(frame, in: context, change: since.map { min(1, max(0, $0 / AgeLook.revealSeconds)) } ?? 1)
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
                Text(result.map { String(format: "%.1f", $0.age) } ?? "Calculating")
                    .font(result == nil ? Font.umbraWide(24, .semibold) : Font.umbraNumber(44))
                    .foregroundStyle(Theme.paper)
                Text(result.map { Self.differenceText($0.difference) } ?? age.text)
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .contentTransition(.numericText())
            }
        }
        .frame(width: 330, height: 300)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY > 0 } action: { isOnScreen = $0 }
        .task(id: waits && moves) {
            guard waits, moves else { return }
            revealStart = Date()
            try? await Task.sleep(for: .seconds(AgeLook.revealSeconds))
            // Went away halfway: it plays again next time.
            if !Task.isCancelled { isRevealed = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(result.map { "Umbra Age \(String(format: "%.1f", $0.age)), \(Self.differenceText($0.difference))" } ?? "Umbra Age: calculating, \(age.text)")
        .accessibilityIdentifier("umbraAge")
    }

    private static func color(_ verdict: AgeLook.Verdict) -> Color {
        switch verdict {
        case .calibrating, .same: return Theme.accent
        case .younger: return Theme.connected
        case .older: return Theme.amber
        }
    }
}

/// Paints a `VortexFrame`: one stroke of paint per layer.
private struct VortexPaint: Sendable {
    /// The colour while Umbra learns you, and the one once your age is known.
    let from, to, bright: Color

    nonisolated func draw(_ frame: VortexFrame, in context: GraphicsContext, change: Double) {
        let main = change >= 1 ? to : mixed(change, in: context.environment)
        for layer in frame.layers {
            let color = (layer.isBright ? bright : main).opacity(layer.opacity)
            if !layer.dots.isEmpty {
                var path = Path()
                for dot in layer.dots {
                    path.addEllipse(in: CGRect(x: dot.x - dot.diameter / 2, y: dot.y - dot.diameter / 2, width: dot.diameter, height: dot.diameter))
                }
                context.fill(path, with: .color(color))
            }
            if !layer.lines.isEmpty {
                var path = Path()
                for line in layer.lines {
                    path.addLines(line.points.map { CGPoint(x: $0.x, y: $0.y) })
                    path.closeSubpath()
                }
                context.stroke(path, with: .color(color), lineWidth: layer.lineWidth)
            }
        }
    }

    private nonisolated func mixed(_ amount: Double, in environment: EnvironmentValues) -> Color {
        let a = from.resolve(in: environment), b = to.resolve(in: environment), t = Float(amount)
        return Color(Color.Resolved(red: a.red + (b.red - a.red) * t, green: a.green + (b.green - a.green) * t,
                                    blue: a.blue + (b.blue - a.blue) * t))
    }
}

/// Calibrating: a softly glowing ring that fills as Umbra learns you, and one pixel per night.
private struct CalibrationCard: View {
    let calibration: HealthState.Calibration
    let moves: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                CalibrationRing(progress: calibration.progress, moves: moves)
                    .frame(width: 76, height: 76)
                VStack(alignment: .leading, spacing: 6) {
                    Text("CALIBRATING")
                        .font(.umbraWide(13))
                        .tracking(1.6)
                        .foregroundStyle(Theme.accent)
                    Text("\(calibration.text). Umbra Age shows after \(calibration.leftText).")
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.paper)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            PixelNights(recorded: calibration.nightsRecorded, needed: calibration.nightsNeeded, moves: moves)
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("calibrationCard")
    }
}

/// The ring: a dim track, the filled part in blue, a light that slowly circles and a breathing glow.
private struct CalibrationRing: View {
    let progress: Double
    let moves: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: PowerSaver.interval(perSecond: 20), paused: reduceMotion || !moves)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let breathe = 0.5 + 0.5 * sin(t * 1.4)
            ZStack {
                // Soft by its gradient and wide lines: a real blur or shadow is worked out again for every picture.
                Circle()
                    .fill(RadialGradient(colors: [Theme.accent.opacity(0.22), Theme.accent.opacity(0)], center: .center, startRadius: 14, endRadius: 50))
                    .padding(-12)
                    .opacity(0.5 + 0.5 * breathe)
                Circle()
                    .stroke(Theme.hairline, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(Theme.accent.opacity(0.12 + 0.14 * breathe), style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle()
                    .trim(from: 0, to: max(0.02, progress))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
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
    let moves: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(reduceMotion || !moves ? .periodic(from: .distantPast, by: 3600) : .periodic(from: .now, by: 0.5)) { timeline in
            let blinkOn = Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            HStack(spacing: 4) {
                ForEach(0..<max(needed, 1), id: \.self) { index in
                    Rectangle()
                        .fill(color(index, blinkOn: blinkOn))
                        .frame(height: 8)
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
                Chevron(size: 14)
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
                    Text("Calibrating: \(state.monitor.text). What's normal for you shows after \(state.monitor.leftText).")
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
        case .calibrating, .noReading, .unavailable: return Theme.mist
        case .inRange: return Theme.paper
        case .high, .low: return Theme.amber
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
            Text("0 to 3, from your heart rate against your last 14 days.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .umbraCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("stressMonitorCard")
    }
}

/// What moves your Umbra Age, one row per habit, years added (+) or taken off (−).
private struct UmbraAgeCard: View {
    let result: UmbraAge.Result
    let pace: PaceOfAging.Result?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let pace {
                PaceLine(pace: pace).padding(.bottom, 24)
            }
            Text("WHAT SHAPES IT").umbraLabelStyle().padding(.bottom, 8)
            ForEach(result.factors.sorted { abs($0.years) > abs($1.years) }) { factor in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(factor.name)
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text("\(factor.value) · typical \(factor.reference)")
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                    }
                    Spacer()
                    Text(String(format: "%+.1f y", factor.years))
                        .font(.umbraNumber(16))
                        .foregroundStyle(factor.years <= -0.05 ? Theme.connected : factor.years >= 0.05 ? Theme.amber : Theme.mist)
                }
                .padding(.vertical, 12)
                .accessibilityElement(children: .combine)
                RowDivider()
            }
            if result.nights < Calibration.umbraAgeFullNights {
                Text("Still learning: \(result.nights) of \(Calibration.umbraAgeFullNights) nights. Until then it can move a lot.")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            Text("Your last 180 days against large studies of how habits change life expectancy. An estimate, not medical advice.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
                .padding(.top, 10)
        }
        .umbraCard()
        .accessibilityIdentifier("umbraAgeCard")
    }
}

/// Pace of aging on its scale from −1× to 3×. In the middle you age a year per year.
private struct PaceLine: View {
    let pace: PaceOfAging.Result

    var body: some View {
        let range = PaceOfAging.range
        let place = (pace.pace - range.lowerBound) / (range.upperBound - range.lowerBound)
        let color = pace.pace < 0.9 ? Theme.connected : pace.pace > 1.1 ? Theme.amber : Theme.accent
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("PACE OF AGING").umbraLabelStyle()
                Spacer()
                Text(pace.text).font(.umbraNumber(24)).foregroundStyle(color)
            }
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.hairline).frame(height: 6)
                    Rectangle().fill(Theme.mist).frame(width: 1.5, height: 14).offset(x: space.size.width / 2)
                    Circle().fill(color).frame(width: 14, height: 14).offset(x: (space.size.width - 14) * place)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 16)
            Text(pace.advice)
                .font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paceOfAging")
    }
}
