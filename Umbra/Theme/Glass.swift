import SwiftUI

extension View {
    /// Apple's liquid glass on iOS 26 and newer: the page bends and shines through. Before that, a blur with a bright edge.
    /// For things that float above a page.
    @ViewBuilder
    func floatingGlass(in shape: some InsettableShape) -> some View {
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: shape)
        } else {
            background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(
                    LinearGradient(colors: [Theme.paper.opacity(0.3), Theme.paper.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.7))
                .shadow(color: Theme.shadow.opacity(0.5), radius: 12, y: 6)
        }
    }
}
