import SwiftUI

/// The tabs and the floating bar at the bottom. Kitchen only shows when it's switched on.
/// Each tab stays alive when you switch away, so it keeps its scroll position.
/// The Coach isn't a tab: it floats as a small bubble above every tab (like WHOOP's coach).
struct RootView: View {
    enum Tab: String, CaseIterable {
        case home = "Home"
        case health = "Health"
        case training = "Training"
        case kitchen = "Kitchen"

        func icon(selected: Bool) -> String {
            switch self {
            case .home: return selected ? "house.fill" : "house"
            case .health: return selected ? "heart.fill" : "heart"
            case .training: return "figure.strengthtraining.functional"
            case .kitchen: return "fork.knife"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .home

    var body: some View {
        @Bindable var model = model
        ZStack {
            HomeView()
                .opacity(tab == .home ? 1 : 0)
                .allowsHitTesting(tab == .home)
            HealthView()
                .opacity(tab == .health ? 1 : 0)
                .allowsHitTesting(tab == .health)
            TrainingView()
                .opacity(tab == .training ? 1 : 0)
                .allowsHitTesting(tab == .training)
            if model.settings.kitchenEnabled {
                KitchenView()
                    .opacity(tab == .kitchen ? 1 : 0)
                    .allowsHitTesting(tab == .kitchen)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The Coach sits next to the tab bar, so it never covers what's on the page.
            HStack(spacing: 10) {
                TabBar(tabs: Tab.allCases.filter { $0 != .kitchen || model.settings.kitchenEnabled }, selection: $tab) { again in
                    model.tabReselected[again, default: 0] += 1
                }
                CoachBubble { model.coachOpen = true }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 4)
        }
        .sheet(isPresented: $model.coachOpen) {
            CompanionView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.ink)
                .presentationCornerRadius(28)
        }
        .fullScreenCover(item: $model.openCheck) { BodyCheckView(check: $0) }
        .onChange(of: tab, initial: true) { _, now in
            model.visibleTab = now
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
    /// Tapped the tab that was already selected.
    var onReselect: (RootView.Tab) -> Void = { _ in }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                Button {
                    if selection == tab { onReselect(tab) }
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
    }
}
