import SwiftUI
import UmbraKit

/// The tabs and the floating bar at the bottom. Kitchen only shows when it's switched on.
/// A tab is built the first time you open it, so Umbra starts lighter. After that it stays alive and keeps its scroll position.
/// The bar follows Apple's guidelines. It stays on pages you open with a back arrow (`navigationDestination`), so you
/// always know where you are. If you want, it slides away while you scroll down (`hidesBarOnScroll`). Pages for one task, with an X (`fullScreenCover`), cover it.
/// The Coach isn't a tab: the animal at the end of the bar opens the chat over the tab you're on.
struct RootView: View {
    enum Tab: String, CaseIterable {
        case home = "Home"
        case health = "Health"
        case training = "Training"
        case kitchen = "Kitchen"

        /// Every icon has an outline and a filled drawing: the tab you're on is the filled one.
        var icon: String {
            switch self {
            case .home: return "house"
            case .health: return "heart"
            case .training: return "dumbbell"
            case .kitchen: return "frying.pan"
            }
        }
    }

    @Environment(AppModel.self) private var model
    @State private var tab: Tab = .home
    @State private var opened: Set<Tab> = [.home]
    @State private var isTyping = false

    var body: some View {
        @Bindable var model = model
        ZStack {
            page(.home, HomeView())
            page(.health, HealthView())
            page(.training, TrainingView())
            if model.settings.kitchenEnabled { page(.kitchen, KitchenView()) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // The keyboard would push the bar up, over what you're typing in.
            if !isTyping {
                TabBar(tabs: Tab.allCases.filter { $0 != .kitchen || model.settings.kitchenEnabled }, selection: $tab) { again in
                    model.tabReselected[again, default: 0] += 1
                } openCoach: {
                    model.coachOpen = true
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
                .modifier(SlidesAway())
                .transition(.opacity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { isTyping = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { isTyping = false }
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
            opened.insert(now)
            model.visibleTab = now
            showLiveOnlyWhereYouSeeIt()
            model.barIsHidden = false
        }
        .onChange(of: model.coachOpen) { showLiveOnlyWhereYouSeeIt() }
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

    /// Home and Health show live heart rate. On the other tabs, or behind the Coach, the band doesn't have to send it.
    private func showLiveOnlyWhereYouSeeIt() {
        model.band.showsLive = (tab == .home || tab == .health) && !model.coachOpen
    }

    @ViewBuilder
    private func page(_ kind: Tab, _ content: some View) -> some View {
        if tab == kind || opened.contains(kind) {
            content
                .opacity(tab == kind ? 1 : 0)
                .allowsHitTesting(tab == kind)
        }
    }
}

/// The bar's place stays, so the page doesn't jump when the bar goes.
private struct SlidesAway: ViewModifier {
    @Environment(AppModel.self) private var model
    /// With VoiceOver the bar always stays: you can't see that a scroll brings it back.
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        let away = model.barIsHidden && model.settings.barHidesOnScroll && !voiceOver
        content
            .offset(y: away ? 120 : 0)
            .opacity(away ? 0 : 1)
            .allowsHitTesting(!away)
            .accessibilityHidden(away)
            .animation(.snappy(duration: 0.3), value: away)
    }
}

extension View {
    /// For a page with the bar under it: scrolling down slides the bar away, if you switched that on.
    /// Leaving or opening a page always brings it back.
    func hidesBarOnScroll() -> some View { modifier(HidesBarOnScroll()) }
}

private struct HidesBarOnScroll: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var scroll = BarScroll()

    private struct Place: Equatable { var offset, end: Double }

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content
                .onScrollGeometryChange(for: Place.self) { page in
                    let top = page.contentInsets.top
                    return Place(offset: (page.contentOffset.y + top).rounded(),
                                 end: (page.contentSize.height + top + page.contentInsets.bottom - page.containerSize.height).rounded())
                } action: { _, now in
                    guard model.settings.barHidesOnScroll else { return }
                    let was = scroll.isHidden
                    scroll.moved(to: now.offset, end: now.end)
                    // Only when this page changed its mind: the pages behind this one also move when numbers come in,
                    // and they would bring the bar straight back.
                    if was != scroll.isHidden { model.barIsHidden = scroll.isHidden }
                }
                .onAppear(perform: showBar)
                .onDisappear(perform: showBar)
                // Another tab shows the bar again without this page going away.
                .onChange(of: model.visibleTab) { scroll.show() }
        } else {
            content
        }
    }

    private func showBar() {
        scroll.show()
        model.barIsHidden = false
    }
}

/// One glass bar: an icon for every tab, and the Coach's animal at the end, like your profile in Instagram.
/// No names: the tab you're on has a pill behind it and its icon fills in.
private struct TabBar: View {
    let tabs: [RootView.Tab]
    @Binding var selection: RootView.Tab
    /// Tapped the tab that was already selected.
    let onReselect: (RootView.Tab) -> Void
    let openCoach: () -> Void
    @Environment(AppModel.self) private var model
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                let isSelected = selection == tab
                Button {
                    if isSelected { onReselect(tab) }
                    withAnimation(.snappy(duration: 0.3)) { selection = tab }
                } label: {
                    TabIcon(name: tab.icon, isSelected: isSelected)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Theme.paper.opacity(0.18))
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.rawValue)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("tab-\(tab.rawValue.lowercased())")
            }
            CoachBubble(open: openCoach)
        }
        .padding(5)
        .frame(height: 62)
        .floatingGlass(model.settings.barGlass, in: Capsule())
    }
}

/// An outline that fills up from the middle when its tab is selected.
private struct TabIcon: View {
    let name: String
    let isSelected: Bool

    var body: some View {
        ZStack {
            Image(systemName: name)
            Image(systemName: name + ".fill")
                .scaleEffect(isSelected ? 1 : 0.4)
                .opacity(isSelected ? 1 : 0)
        }
        .font(.system(size: 22, weight: .medium))
        .foregroundStyle(Theme.paper)
    }
}
