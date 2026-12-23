import SwiftUI
import UmbraKit

enum PainLook {
    static func color(_ pain: Int) -> Color { pain >= 6 ? Theme.crimson : pain >= 4 ? Theme.amber : Theme.jade }

    static func word(_ pain: Int) -> String {
        switch pain {
        case 0: return "Nothing"
        case 1...3: return "I notice it"
        case 4...5: return "It bothers me"
        case 6...7: return "It really hurts"
        default: return "Very bad"
        }
    }
}

/// 0 to 10, one tap.
struct PainScale: View {
    let selected: Int?
    let pick: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(0...10, id: \.self) { pain in
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pick(pain) }
                    } label: {
                        Text("\(pain)")
                            .font(.umbraWide(13, .semibold))
                            .foregroundStyle(selected == pain ? Theme.ink : Theme.paper)
                            .frame(width: 28, height: 28)
                            .background(selected == pain ? PainLook.color(pain) : PainLook.color(pain).opacity(0.16), in: Circle())
                            .scaleEffect(selected == pain ? 1.15 : 1)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Pain \(pain) out of 10")
                    .accessibilityIdentifier("pain-\(pain)")
                }
            }
            Text(selected.map(PainLook.word) ?? "0 is nothing, 10 is the worst")
                .font(.umbraWide(12, .medium))
                .foregroundStyle(Theme.mist)
        }
    }
}

/// "How is your left knee today?" on the Training tab, only on days Umbra needs to know.
struct InjuryCheckIn: View {
    let injury: Injury
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How is your \(injury.title.lowercased()) today?")
                .font(.umbraWide(16, .semibold))
                .foregroundStyle(Theme.paper)
            PainScale(selected: nil) { pain in withAnimation(.snappy) { model.checkInjury(injury.id, pain: pain) } }
        }
        .padding(.vertical, 6)
    }
}

/// The body with a dot on every place you can log. Tap where it hurts.
struct BodyMap: View {
    let injuries: [Injury]
    let tap: (InjuryArea, Injury.Side) -> Void

    private struct Spot: Identifiable {
        let area: InjuryArea
        let side: Injury.Side
        let x: Double, y: Double
        var id: String { area.rawValue + side.rawValue }
    }

    /// Seen from the front, so your left is on the right.
    private static let spots: [Spot] = {
        let paired: [(InjuryArea, Double, Double)] = [
            (.shoulder, 0.665, 0.215), (.elbow, 0.765, 0.375), (.wrist, 0.83, 0.51), (.hip, 0.625, 0.475), (.groin, 0.545, 0.535),
            (.hamstring, 0.6, 0.62), (.knee, 0.595, 0.72), (.calf, 0.6, 0.82), (.ankle, 0.59, 0.925)
        ]
        return [Spot(area: .neck, side: .both, x: 0.5, y: 0.165), Spot(area: .lowerBack, side: .both, x: 0.5, y: 0.405)]
            + paired.flatMap { [Spot(area: $0.0, side: .left, x: $0.1, y: $0.2), Spot(area: $0.0, side: .right, x: 1 - $0.1, y: $0.2)] }
    }()

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                figure(size)
                ForEach(Self.spots) { spot in
                    let pain = injuries.first { $0.isActive && $0.area == spot.area && ($0.side == spot.side || $0.side == .both || spot.side == .both) }?.pain
                    Button { tap(spot.area, spot.side) } label: {
                        ZStack {
                            if let pain {
                                Circle().fill(PainLook.color(pain).opacity(0.28)).frame(width: 30, height: 30)
                                Circle().fill(PainLook.color(pain)).frame(width: 15, height: 15)
                            } else {
                                Circle().fill(Theme.accent.opacity(0.55)).frame(width: 8, height: 8)
                            }
                        }
                        .frame(width: 32, height: 32)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .position(x: size.width * spot.x, y: size.height * spot.y)
                    .accessibilityLabel(spot.side == .both ? spot.area.title : "\(spot.side.title) \(spot.area.title.lowercased())")
                    .accessibilityIdentifier("spot-\(spot.id)")
                }
            }
        }
        .frame(width: 230, height: 400)
    }

    private func figure(_ size: CGSize) -> some View {
        // Read here, not inside the drawing, so a new theme redraws it.
        let skin = Theme.cardRaised
        return Canvas { context, _ in
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: size.width * x, y: size.height * y) }
            func limb(_ points: [(Double, Double)], _ width: CGFloat) {
                var path = Path()
                path.addLines(points.map { point($0.0, $0.1) })
                context.stroke(path, with: .color(skin), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            context.fill(Path(ellipseIn: CGRect(x: size.width * 0.5 - 23, y: size.height * 0.02, width: 46, height: 52)), with: .color(skin))
            limb([(0.5, 0.13), (0.5, 0.2)], 20)
            limb([(0.38, 0.225), (0.62, 0.225)], 32)
            limb([(0.45, 0.25), (0.46, 0.46), (0.54, 0.46), (0.55, 0.25)], 38)
            limb([(0.5, 0.3), (0.5, 0.45)], 40)
            for mirror in [false, true] {
                func m(_ x: Double) -> Double { mirror ? 1 - x : x }
                limb([(m(0.665), 0.225), (m(0.765), 0.375), (m(0.83), 0.51), (m(0.85), 0.55)], 20)
                limb([(m(0.575), 0.5), (m(0.595), 0.72)], 34)
                limb([(m(0.595), 0.72), (m(0.59), 0.93)], 22)
                limb([(m(0.59), 0.95), (m(0.64), 0.965)], 16)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The injury log: the body map, what's going on now, and what's over.
struct InjuryLogView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var logging: NewInjury?

    struct NewInjury: Identifiable {
        let area: InjuryArea
        let side: Injury.Side
        var id: String { area.rawValue + side.rawValue }
    }

    var body: some View {
        let active = model.activeInjuries
        let healed = model.care.injuries.filter { !$0.isActive }.sorted { ($0.healedAt ?? .distantPast) > ($1.healedAt ?? .distantPast) }
        VStack(spacing: 0) {
            BackBar(title: "INJURIES") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    VStack(spacing: 6) {
                        Text("Tap where it hurts").font(.umbraWide(20)).foregroundStyle(Theme.paper)
                        HStack {
                            Text("RIGHT").umbraLabelStyle()
                            Spacer()
                            Text("LEFT").umbraLabelStyle()
                        }
                        .frame(width: 230)
                        BodyMap(injuries: active) { area, side in logging = NewInjury(area: area, side: side) }
                    }
                    .frame(maxWidth: .infinity)

                    if !active.isEmpty {
                        VStack(alignment: .leading, spacing: 26) {
                            TrainingTitle("NOW")
                            ForEach(active) { injury in
                                InjuryPanel(injury: injury)
                                if injury.id != active.last?.id { RowDivider() }
                            }
                        }
                    }
                    if !healed.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            TrainingTitle("HEALED")
                            ForEach(healed) { injury in
                                HStack {
                                    Text(injury.title).font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper)
                                    Spacer()
                                    Text("\(injury.days(until: injury.healedAt ?? Date())) days").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                                }
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                                .contextMenu {
                                    Button(role: .destructive) { withAnimation(.snappy) { model.deleteInjury(injury.id) } } label: { Label("Delete", systemImage: "trash") }
                                }
                                RowDivider()
                            }
                        }
                    }
                    Text("Umbra can't examine you. See a doctor or physio for swelling, numbness, a joint that locks or gives way, pain after a fall, or pain that isn't better after two weeks.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(item: $logging) { new in
            LogInjurySheet(area: new.area, side: new.side)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }
}

/// One injury now: today's number, what to skip and for how long, what still works, and the rebuilding step.
private struct InjuryPanel: View {
    let injury: Injury
    @Environment(AppModel.self) private var model

    var body: some View {
        let advice = InjuryAdvice.make(for: injury, now: Date())
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(injury.title).font(.umbraWide(20)).foregroundStyle(Theme.paper)
                Spacer()
                Text("Day \(injury.days(until: Date()) + 1)").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
            }
            Text(advice.headline).font(.umbraWide(15, .semibold)).foregroundStyle(PainLook.color(injury.pain))
            PainScale(selected: injury.pain) { model.checkInjury(injury.id, pain: $0) }
            if injury.checks.count > 1 { PainLine(checks: injury.checks) }

            if let someone = advice.seeSomeone {
                Label(someone, systemImage: "stethoscope")
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.amber)
                    .fixedSize(horizontal: false, vertical: true)
            }
            line("NOT NOW", advice.skip)
            line("STILL FINE", advice.still)
            if injury.pain < 8 { rebuild }
            if let finding = injury.finding { line("YOUR CHECK FITTED", finding) }

            HStack(spacing: 22) {
                if model.settings.bodyChecksEnabled, let check = BodyCheck.check(injury.area) {
                    Button("Find the cause") { model.openCheck = check }
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("findCause")
                }
                Button("It's healed") { withAnimation(.snappy) { model.healInjury(injury.id) } }
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("healed-\(injury.area.rawValue)")
                Spacer()
                Button { withAnimation(.snappy) { model.deleteInjury(injury.id) } } label: { Image(systemName: "trash") }
                    .foregroundStyle(Theme.mist)
                    .accessibilityLabel("Delete \(injury.title)")
            }
            .font(.umbraWide(14, .semibold))
            .buttonStyle(.plain)
        }
        .animation(.snappy, value: injury.pain)
    }

    private var rebuild: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { step in
                    VStack(alignment: .leading, spacing: 5) {
                        Capsule().fill(step <= injury.stage ? Theme.accent : Theme.hairline).frame(height: 4)
                        Text(InjuryAdvice.stageNames[step])
                            .font(.umbraWide(11, .semibold))
                            .foregroundStyle(step == injury.stage ? Theme.paper : Theme.mist)
                    }
                }
            }
            ForEach(injury.area.rebuild[injury.stage].compactMap(TrainingLibrary.movement)) { movement in
                MovementRow(movement: movement, showsSets: false)
            }
        }
    }

    private func line(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.umbraWide(10)).tracking(1.4).foregroundStyle(Theme.mist)
            Text(text).font(.umbraWide(14, .medium)).foregroundStyle(Theme.paper).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Pain over time as a quiet line: down is good.
private struct PainLine: View {
    let checks: [Injury.Check]

    private static func points(_ checks: [Injury.Check], in size: CGSize) -> [CGPoint] {
        let step = size.width / CGFloat(max(1, checks.count - 1))
        let height = size.height - 8
        return checks.enumerated().map { index, check in
            let calm = 1 - CGFloat(check.pain) / 10
            return CGPoint(x: step * CGFloat(index), y: 4 + height * calm)
        }
    }

    var body: some View {
        let shown = Array(checks.suffix(21))
        GeometryReader { geometry in
            let points = Self.points(shown, in: geometry.size)
            Path { $0.addLines(points) }
                .stroke(Theme.accent.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            if let last = points.last {
                Circle().fill(PainLook.color(shown.last?.pain ?? 0)).frame(width: 8, height: 8).position(last)
            }
        }
        .frame(height: 46)
        .accessibilityLabel("Pain went from \(shown.first?.pain ?? 0) to \(shown.last?.pain ?? 0)")
    }
}

private struct LogInjurySheet: View {
    let area: InjuryArea
    @State var side: Injury.Side
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pain: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(area.title).font(.umbraWide(22)).foregroundStyle(Theme.paper)
            if area != .neck, area != .lowerBack {
                Picker("Side", selection: $side) {
                    ForEach(Injury.Side.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("How much does it hurt when you use it?").font(.umbraWide(15, .medium)).foregroundStyle(Theme.mist)
                PainScale(selected: pain) { pain = $0 }
            }
            Spacer()
            Button {
                if let pain { model.logInjury(area, side: side, pain: pain) }
                dismiss()
            } label: {
                Text("Save").font(.umbraWide(16, .semibold)).foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(pain == nil ? Theme.mist : Theme.accent, in: Capsule())
            }
            .disabled(pain == nil)
            .accessibilityIdentifier("saveInjury")
        }
        .padding(24)
        .padding(.top, 8)
    }
}
