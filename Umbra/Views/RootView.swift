import SwiftUI

/// The tabs and the floating bar at the bottom. Kitchen only shows when it's switched on.
/// Each tab stays alive when you switch away, so it keeps its scroll position.
struct RootView: View {
    enum Tab: String, CaseIterable {
        case home = "Home"
        case health = "Health"
        case kitchen = "Kitchen"
        case companion = "Coach"

        func icon(selected: Bool) -> String {
            switch self {
            case .home: return selected ? "house.fill" : "house"
            case .health: return selected ? "heart.fill" : "heart"
            case .kitchen: return "fork.knife"
            case .companion: return "sparkles"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .home
    @State private var keyboardUp = false

    var body: some View {
        ZStack {
            HomeView()
                .opacity(tab == .home ? 1 : 0)
                .allowsHitTesting(tab == .home)
            HealthView()
                .opacity(tab == .health ? 1 : 0)
                .allowsHitTesting(tab == .health)
            if model.settings.kitchenEnabled {
                KitchenView()
                    .opacity(tab == .kitchen ? 1 : 0)
                    .allowsHitTesting(tab == .kitchen)
            }
            if tab == .companion {
                CompanionView()
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // Out of the way while typing in the Companion.
            if !(keyboardUp && tab == .companion) {
                TabBar(tabs: Tab.allCases.filter { $0 != .kitchen || model.settings.kitchenEnabled }, selection: $tab)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
        .onChange(of: model.requestedTab) { _, requested in
            if let requested {
                withAnimation(.snappy(duration: 0.25)) { tab = requested }
                model.requestedTab = nil
            }
        }
        .onChange(of: model.settings.kitchenEnabled) { _, on in
            if !on, tab == .kitchen { tab = .home }
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

private struct TabBar: View {
    let tabs: [RootView.Tab]
    @Binding var selection: RootView.Tab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon(selected: selection == tab))
                            .font(.system(size: 19, weight: .regular))
                            .frame(height: 22)
                        Text(tab.rawValue)
                            .font(.umbraWide(11, .semibold))
                    }
                    .foregroundStyle(selection == tab ? Theme.paper : Theme.mist)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
                .accessibilityIdentifier("tab-\(tab.rawValue.lowercased())")
            }
        }
        .padding(.horizontal, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Theme.cardRaised.opacity(0.7), in: Capsule())
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
}
