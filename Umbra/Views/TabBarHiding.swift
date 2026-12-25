import SwiftUI

private struct HomeTabKey: EnvironmentKey {
    static let defaultValue: RootView.Tab? = nil
}

extension EnvironmentValues {
    /// The tab a page was opened from.
    var homeTab: RootView.Tab? {
        get { self[HomeTabKey.self] }
        set { self[HomeTabKey.self] = newValue }
    }
}

extension View {
    /// For pages you open from a tab (they have a back arrow): the tab bar makes room while they're on screen.
    func hidesTabBar(_ hides: Bool = true) -> some View { modifier(HidesTabBar(hides: hides)) }
}

private struct HidesTabBar: ViewModifier {
    let hides: Bool
    @Environment(\.homeTab) private var tab
    @Environment(AppModel.self) private var model
    /// Every open page counts for itself. Going deeper, the next page is there before this one leaves, so the bar stays away.
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear {
                if hides, let tab { model.openPages[tab, default: []].insert(id) }
            }
            .onDisappear {
                if let tab { model.openPages[tab]?.remove(id) }
            }
    }
}
