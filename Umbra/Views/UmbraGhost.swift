import SwiftUI

/// Umbra's ghost in pixel art, in the look you chose (see `GhostStyle`).
struct UmbraGhost: View {
    /// Shows this one instead of your choice (for the picker).
    var style: GhostStyle?
    /// 1 = eyes open, 0 = closed.
    var eyes: Double = 1
    /// Below 0 looks left, above 0 looks right. Pixels move one step at a time.
    var look: Double = 0
    var mouthOpen = false
    /// Goes through the hem's frames as it grows.
    var sway: Double = 0
    @AppStorage(GhostStyle.key) private var chosen = GhostStyle.shadow

    private var frame: GhostStyle.Frame {
        if mouthOpen { return .talking }
        if eyes <= 0.5 { return .closed }
        if look < -0.4 { return .left }
        if look > 0.4 { return .right }
        return GhostStyle.Frame(rawValue: Int(abs(sway)) % 3) ?? .hem0
    }

    var body: some View {
        let rows = (style ?? chosen).rows(frame)
        Canvas { context, size in
            let cell = min(size.width, size.height) / 24
            let left = (size.width - cell * 24) / 2
            let top = (size.height - cell * 24) / 2
            // Neighbours with the same colour are drawn as one bar: far fewer shapes per frame.
            for (y, row) in rows.enumerated() {
                var x = 0
                while x < row.count {
                    var end = x + 1
                    while end < row.count, row[end] == row[x] { end += 1 }
                    if let color = GhostStyle.color(row[x]) {
                        // A hair of overlap, so no thin lines show between the pixels.
                        let bar = CGRect(x: left + CGFloat(x) * cell, y: top + CGFloat(y) * cell,
                                         width: CGFloat(end - x) * cell + 0.3, height: cell + 0.3)
                        context.fill(Path(bar), with: .color(color))
                    }
                    x = end
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Tap a ghost to make it yours.
struct GhostPicker: View {
    @Environment(AppModel.self) private var model
    @AppStorage(GhostStyle.key) private var chosen = GhostStyle.shadow

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
            ForEach(GhostStyle.allCases) { style in
                let on = style == chosen && !model.avatar.isCustom
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) {
                        model.avatar.reset()
                        chosen = style
                    }
                } label: {
                    VStack(spacing: 6) {
                        UmbraGhost(style: style)
                            .frame(width: 54, height: 54)
                            .scaleEffect(on ? 1.12 : 1)
                            .opacity(on ? 1 : 0.6)
                        Text(style.title)
                            .font(.umbraWide(11, .semibold))
                            .foregroundStyle(on ? Theme.paper : Theme.mist)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("ghost-\(style.rawValue)")
            }
        }
        .padding(.vertical, 8)
    }
}

/// The ghost at home in its bubble. It costs almost nothing: no running clock, only a blink or a glance now and then,
/// and a little hop when you change tabs.
struct GhostInBubble: View {
    let size: CGFloat
    /// Changing this makes it hop.
    var hop: String = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var eyes = 1.0
    @State private var look = 0.0
    @State private var lift: CGFloat = 0

    private var still: Bool { reduceMotion || AppModel.isUITesting }

    var body: some View {
        UmbraGhost(eyes: eyes, look: look)
            .frame(width: size, height: size)
            .offset(y: lift)
            .task(id: phase) {
                guard phase == .active, !still else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 4...9)))
                    guard !Task.isCancelled else { return }
                    if Int.random(in: 0..<3) == 0 {
                        look = [-1.0, 1.0, 0].randomElement() ?? 0
                    } else {
                        eyes = 0
                        try? await Task.sleep(for: .milliseconds(150))
                        eyes = 1
                    }
                }
            }
            .onChange(of: hop) {
                guard !still else { return }
                withAnimation(.easeOut(duration: 0.12)) { lift = -size * 0.09 }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45).delay(0.12)) { lift = 0 }
            }
    }
}
