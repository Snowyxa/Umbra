import SwiftUI
import UmbraKit

/// The start button of Stretching: a moon in Umbra's shadow. The more you stretched this week (the Bend-O-Meter),
/// the further the shadow slides off and the more light you see. Tap it to start today's routine.
struct StretchMoon: View {
    let reading: BendMeter.Reading
    let length: String
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var light = 0.0

    private static let size: CGFloat = 216

    var body: some View {
        // Never fully dark: a thin edge of light shows there is something to uncover.
        let slide = 5 + 38 * light
        ZStack {
            Circle()
                .fill(LinearGradient(colors: [Theme.indigo, Theme.accent], startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Theme.accent.opacity(0.18 + 0.22 * light), radius: 26)
            Circle()
                .fill(Theme.cardRaised)
                .overlay {
                    VStack(spacing: 10) {
                        Image(systemName: reading.stretchedToday ? "checkmark" : "play.fill")
                            .font(.system(size: 30, weight: .medium))
                            .foregroundStyle(Theme.accent)
                        Text(reading.stretchedToday ? "Done today" : "Start")
                            .font(.umbraWide(22, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text(length)
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                }
                .offset(x: -slide * 0.8, y: -slide * 0.6)
        }
        .frame(width: Self.size, height: Self.size)
        // Moon and shadow together stay in the middle.
        .offset(x: slide * 0.4, y: slide * 0.3)
        .contentShape(Circle())
        .onChange(of: reading.score, initial: true) { shine() }
        .onChange(of: model.visibleTab) { _, tab in
            guard tab == .training, !reduceMotion else { return }
            light = 0
            shine()
        }
    }

    private func shine() {
        let target = Double(reading.score) / 100
        guard !reduceMotion else { light = target; return }
        withAnimation(.easeOut(duration: 1.1).delay(0.1)) { light = target }
    }
}
