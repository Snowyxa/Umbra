import SwiftUI
import UmbraKit

/// Sleep · Recovery · Strain. Recovery sits in the middle and is a little larger.
struct RingsRow: View {
    let rings: [DashboardState.Ring]
    /// Tapped ring: 0 sleep, 1 recovery, 2 strain.
    var onTap: ((Int) -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ForEach(Array(rings.enumerated()), id: \.element.id) { index, ring in
                RingView(ring: ring, diameter: index == 1 ? 118 : 96, lineWidth: index == 1 ? 9 : 7)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { onTap?(index) }
                    .accessibilityAddTraits(onTap == nil ? [] : .isButton)
            }
        }
    }
}

struct RingView: View {
    let ring: DashboardState.Ring
    let diameter: CGFloat
    let lineWidth: CGFloat

    /// All rings sit in the same height, so their titles line up.
    static let slotHeight: CGFloat = 118

    @State private var shownFraction: Double = 0

    var body: some View {
        let color = Theme.ring(ring.kind)
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .stroke(Theme.hairline, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: shownFraction)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(ring.value)
                    .font(.umbraNumber(diameter * 0.24))
                    .foregroundStyle(Theme.paper)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .padding(lineWidth * 2)
            }
            .frame(width: diameter, height: diameter)
            .frame(height: RingView.slotHeight)

            Text(ring.title)
                .umbraLabelStyle()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ring.title.capitalized) \(ring.value)")
        .accessibilityIdentifier("ring-\(ring.title)")
        .onAppear { animate(to: ring.fraction) }
        .onChange(of: ring.fraction) { _, newValue in animate(to: newValue) }
    }

    private func animate(to fraction: Double) {
        withAnimation(.easeOut(duration: 0.7)) {
            shownFraction = fraction
        }
    }
}
