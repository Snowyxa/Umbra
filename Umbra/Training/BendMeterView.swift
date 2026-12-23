import SwiftUI
import UmbraKit

/// The Bend-O-Meter: a board that bends into Umbra's U as your body gets looser, with the creature sitting on it.
struct BendMeterView: View {
    let reading: BendMeter.Reading
    let streak: Int
    @Environment(AppModel.self) private var model
    @State private var shown = 0.0

    private var target: Double { Double(reading.score) / 100 }

    var body: some View {
        VStack(spacing: 18) {
            ZStack(alignment: .bottom) {
                BendBoard(bend: 1)
                    .fill(Theme.hairline.opacity(0.6))
                BendBoard(bend: shown)
                    .fill(LinearGradient(colors: [Theme.accent, Theme.indigo], startPoint: .leading, endPoint: .trailing))
                    .shadow(color: Theme.accent.opacity(0.35), radius: 10)
                UmbraCreature(eyes: reading.stretchedToday ? 1 : 0)
                    .frame(width: 58, height: 58)
                    .padding(.bottom, 16)
            }
            .frame(height: 118)
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(reading.score)")
                        .font(.umbraNumber(44))
                        .foregroundStyle(Theme.paper)
                        .contentTransition(.numericText())
                    Text("/ 100").font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                }
                Text(reading.word).font(.umbraWide(16, .semibold)).foregroundStyle(Theme.paper)
                Text(streak > 0 ? "\(streak) \(streak == 1 ? "day" : "days") in a row" : "Eight minutes today starts a streak")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Bend-O-Meter \(reading.score) out of 100. \(reading.word)")
            .accessibilityIdentifier("bendMeter")

            HStack(spacing: 14) {
                ForEach(BendMeter.Region.allCases) { region in
                    VStack(spacing: 7) {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.hairline)
                                Capsule().fill(region == reading.stiffest ? Theme.paper.opacity(0.7) : Theme.accent)
                                    .frame(width: barWidth(region, in: geometry.size.width))
                            }
                        }
                        .frame(height: 5)
                        Text(region.rawValue).font(.umbraWide(10, .medium)).foregroundStyle(Theme.mist).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(region.rawValue) \(Int((reading.regions[region] ?? 0) * 100)) percent")
                }
            }
        }
        .onChange(of: reading.score, initial: true) { bendTo(target) }
        // It bends again each time you come back to the tab.
        .onChange(of: model.visibleTab) { _, tab in
            guard tab == .training else { return }
            shown = 0
            bendTo(target)
        }
    }

    /// The bars grow together with the bending board.
    private func barWidth(_ region: BendMeter.Region, in width: CGFloat) -> CGFloat {
        guard target > 0 else { return 5 }
        let filled: Double = (reading.regions[region] ?? 0) * max(0, min(1, shown / target))
        return max(5, width * CGFloat(filled))
    }

    private func bendTo(_ value: Double) {
        withAnimation(.spring(response: 0.9, dampingFraction: 0.55).delay(0.1)) { shown = value }
    }
}

/// A tapered blade of fixed length: flat at 0, half a circle at 1. Its lowest point stays at the bottom.
struct BendBoard: Shape {
    var bend: Double

    var animatableData: Double {
        get { bend }
        set { bend = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let length = min(rect.width * 0.86, rect.height * 2.7)
        // The spring overshoots a little, so allow a bit past both ends.
        let turn = Double.pi * min(max(bend, -0.1), 1.08)
        let steps = 48
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for step in 0...steps {
            let share = Double(step) / Double(steps) - 0.5
            let angle = share * turn
            let along = abs(turn) < 0.001 ? share * length : length / turn * sin(angle)
            let up = abs(turn) < 0.001 ? 0 : length / turn * (1 - cos(angle))
            let half = 6.5 * pow(cos(share * .pi), 0.6)
            let x = rect.midX + along, y = rect.maxY - 8 - up
            top.append(CGPoint(x: x - sin(angle) * half, y: y - cos(angle) * half))
            bottom.append(CGPoint(x: x + sin(angle) * half, y: y + cos(angle) * half))
        }
        var path = Path()
        path.addLines(top + bottom.reversed())
        path.closeSubpath()
        return path
    }
}
