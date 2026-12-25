import SwiftUI
import UmbraKit

extension View {
    /// Apple's liquid glass on iOS 26 and newer: the page bends and shines through. Before that, a blur with a bright edge.
    /// For things that float above a page. `look` says how much of the page shows.
    @ViewBuilder
    func floatingGlass(_ look: BarGlass = .glass, in shape: some InsettableShape) -> some View {
        if #available(iOS 26.0, *) {
            background(look.fill, in: shape)
                .glassEffect(look.material, in: shape)
        } else {
            background(look.fill, in: shape)
                .background(.ultraThinMaterial.opacity(look == .clear ? 0.75 : 1), in: shape)
                .overlay(shape.strokeBorder(
                    LinearGradient(colors: [Theme.paper.opacity(0.3), Theme.paper.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.7))
                .shadow(color: Theme.shadow.opacity(0.5), radius: 12, y: 6)
        }
    }
}

private extension BarGlass {
    /// The page's own colour over the glass. Clear glass keeps a little, so the icons stay readable on a busy page.
    var fill: Color {
        switch self {
        case .solid: return Theme.cardRaised
        case .tinted: return Theme.ink.opacity(0.6)
        case .glass: return .clear
        case .clear: return Theme.ink.opacity(0.2)
        }
    }

    @available(iOS 26.0, *)
    var material: Glass { (self == .clear ? Glass.clear : Glass.regular).interactive() }
}
