import SwiftUI
import WebKit
import RecipeKit

/// The third tab on a recipe: tick what you need, and it goes on your list with the amounts for your servings.
struct RecipeShoppingPanel: View {
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    /// Ingredients you switched on or off yourself. Everything else follows the rule: all but salt, oil and other basics.
    @State private var flipped: Set<Ingredient.ID> = []
    @State private var added = false
    @State private var showList = false

    private func isOn(_ item: Ingredient) -> Bool { ShoppingList.isPantry(item) == flipped.contains(item.id) }

    var body: some View {
        let items = recipe.ingredients
        let chosen = items.filter(isOn)
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    let name = KitchenModel.shopName(item) ?? item.name
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { flipped.formSymmetricDifference([item.id]); added = false }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: isOn(item) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20))
                                .foregroundStyle(isOn(item) ? Theme.accent : Theme.hairline)
                            Text(name).font(.umbraWide(15, .medium)).foregroundStyle(isOn(item) ? Theme.paper : Theme.mist).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Text(item.amountText(system: .metric)).font(.umbraNumber(15)).foregroundStyle(Theme.mist)
                        }
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    RowDivider()
                }
            }
            Button {
                if added { showList = true } else {
                    model.kitchen.addToShopping(chosen, from: recipe)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    withAnimation(.snappy) { added = true }
                }
            } label: {
                Label(added ? "Added. Open the list" : "Add \(chosen.count) to my list", systemImage: added ? "checkmark" : "cart")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(added ? Theme.accent : Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(added ? Theme.card : (chosen.isEmpty ? Theme.mist : Theme.accent), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(chosen.isEmpty)
            .accessibilityIdentifier("addToShopping")
        }
        // Shop names come first, so the list says what's on the shelf.
        .task { await model.kitchen.addDutchNames(recipe.id) }
        .fullScreenCover(isPresented: $showList) { ShoppingView() }
    }
}

/// Everything you still need. Works offline; only looking inside a shop needs internet.
struct ShoppingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var looking: ShoppingItem?

    var body: some View {
        let kitchen = model.kitchen
        let open = kitchen.shopping.filter { !$0.done }
        let done = kitchen.shopping.filter(\.done)
        VStack(spacing: 0) {
            ZStack {
                Text("SHOPPING").font(.umbraWide(14)).tracking(1.6).foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closeShopping")
                    Spacer()
                    if !open.isEmpty {
                        ShareLink(item: ShoppingList.text(kitchen.shopping)) {
                            Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Send the list")
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack(spacing: 10) {
                        Image(systemName: "plus").foregroundStyle(Theme.accent)
                        TextField("", text: $typed, prompt: Text("Add something, like 500 g gehakt").foregroundStyle(Theme.mist))
                            .font(.umbraWide(15, .medium))
                            .foregroundStyle(Theme.paper)
                            .submitLabel(.done)
                            .onSubmit(add)
                            .accessibilityIdentifier("shoppingField")
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(Theme.card, in: Capsule())

                    VStack(alignment: .leading, spacing: 12) {
                        Text("YOUR SHOPS").umbraLabelStyle()
                        Chips(items: Shop.allCases, isOn: { kitchen.shops.contains($0) }, title: \.title) { kitchen.toggleShop($0) }
                    }

                    if kitchen.shopping.isEmpty {
                        VStack(spacing: 10) {
                            UmbraCreature().frame(width: 84, height: 84)
                            Text("Nothing to buy").font(.umbraWide(17)).foregroundStyle(Theme.paper)
                            Text("Open a recipe and tap Shopping.").font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                    }
                    if !open.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(open) { row($0) }
                        }
                    }
                    if !done.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("IN THE BASKET").umbraLabelStyle()
                                Spacer()
                                Button("Clear") { withAnimation(.snappy) { kitchen.clearBought() } }
                                    .font(.umbraWide(13, .semibold))
                                    .foregroundStyle(Theme.accent)
                                    .accessibilityIdentifier("clearBought")
                            }
                            ForEach(done) { row($0) }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.ink.ignoresSafeArea())
        .fullScreenCover(item: $looking) { ShopSearchView(start: $0.id) }
    }

    private func add() {
        withAnimation(.snappy) { model.kitchen.addToShopping(typed: typed) }
        typed = ""
    }

    private func row(_ item: ShoppingItem) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy) { model.kitchen.toggleBought(item.id) }
                } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(item.done ? Theme.accent : Theme.hairline)
                        .frame(width: 32, height: 44)
                }
                .accessibilityLabel(item.done ? "Put \(item.name) back" : "Tick \(item.name)")
                .accessibilityIdentifier("tick-\(item.name)")
                Button { looking = item } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            (Text(item.amountText.isEmpty ? "" : item.amountText + " ").font(.umbraWide(15)) + Text(item.name).font(.umbraWide(15, .medium)))
                                .foregroundStyle(item.done ? Theme.mist : Theme.paper)
                                .strikethrough(item.done, color: Theme.mist)
                                .multilineTextAlignment(.leading)
                            let detail = ([item.original].compactMap { $0 } + item.recipes).joined(separator: " · ")
                            if !detail.isEmpty { Text(detail).font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist).lineLimit(1) }
                        }
                        Spacer(minLength: 8)
                        if !item.done { Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.accent) }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityHint("Look for it in your shops")
            }
            .buttonStyle(.plain)
            .padding(.vertical, 8)
            .contextMenu {
                Button(role: .destructive) { withAnimation(.snappy) { model.kitchen.removeFromShopping(item.id) } } label: { Label("Remove", systemImage: "trash") }
            }
            RowDivider()
        }
    }
}

/// The shop's own search page for one thing on your list. Switch shops at the top, walk through the list at the bottom.
private struct ShopSearchView: View {
    let start: ShoppingItem.ID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var current: ShoppingItem.ID?
    @State private var shop: Shop?
    @State private var state = ShopPage.LoadState.loading
    @State private var attempt = 0

    var body: some View {
        let list = model.kitchen.shopping
        let index = list.firstIndex { $0.id == current ?? start }
        let item = index.map { list[$0] }
        let chosen = shop ?? model.kitchen.shops.first ?? .colruyt

        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
                .accessibilityIdentifier("closeShop")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(model.kitchen.shops) { option in
                            Button { withAnimation(.snappy(duration: 0.2)) { shop = option } } label: {
                                Text(option.title)
                                    .font(.umbraWide(13, .semibold))
                                    .foregroundStyle(option == chosen ? Theme.ink : Theme.paper)
                                    .padding(.horizontal, 14)
                                    .frame(height: 34)
                                    .background(option == chosen ? Theme.paper : Theme.card, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(.trailing, 12)
            .padding(.bottom, 8)

            ZStack {
                if let url = item.flatMap({ chosen.searchURL(for: $0.searchTerm) }) {
                    ShopPage(url: url, attempt: attempt, state: $state)
                }
                switch state {
                case .loading:
                    ProgressView().tint(Theme.accent).padding(18).background(.ultraThinMaterial, in: Circle())
                case .failed:
                    VStack(spacing: 14) {
                        UmbraCreature(eyes: 0).frame(width: 80, height: 80)
                        Text("Can't reach \(chosen.title)").font(.umbraWide(17)).foregroundStyle(Theme.paper)
                        Text("Looking in a shop needs internet. Your list works without it.")
                            .font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist).multilineTextAlignment(.center)
                        Button("Try again") { state = .loading; attempt += 1 }
                            .font(.umbraWide(15, .semibold)).foregroundStyle(Theme.accent)
                    }
                    .padding(30)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.ink)
                case .ready:
                    EmptyView()
                }
            }

            if let item, let index {
                HStack(spacing: 6) {
                    step("chevron.left", "Previous", to: index > 0 ? list[index - 1].id : nil)
                    VStack(spacing: 2) {
                        Text(item.name).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper).lineLimit(1)
                        Text([item.amountText, "\(index + 1) of \(list.count)"].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
                    }
                    .frame(maxWidth: .infinity)
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        withAnimation(.snappy) { model.kitchen.toggleBought(item.id) }
                    } label: {
                        Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 26)).foregroundStyle(item.done ? Theme.accent : Theme.mist).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(item.done ? "In the basket" : "Tick \(item.name)")
                    step("chevron.right", "Next", to: index + 1 < list.count ? list[index + 1].id : nil)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private func step(_ symbol: String, _ label: String, to id: ShoppingItem.ID?) -> some View {
        Button { current = id } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(id == nil ? Theme.hairline : Theme.accent).frame(width: 44, height: 44)
        }
        .disabled(id == nil)
        .accessibilityLabel(label)
    }
}

/// The shop's website. It keeps the shop's own cookies, so your store and cookie choice are remembered.
/// Umbra adds nothing to the page and reads nothing from it.
private struct ShopPage: UIViewRepresentable {
    enum LoadState { case loading, ready, failed }

    let url: URL
    let attempt: Int
    @Binding var state: LoadState

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.isOpaque = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.page = self
        guard context.coordinator.shown != url || context.coordinator.attempt != attempt else { return }
        context.coordinator.shown = url
        context.coordinator.attempt = attempt
        view.load(URLRequest(url: url, timeoutInterval: 20))
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var page: ShopPage
        var shown: URL?
        var attempt = 0

        init(_ page: ShopPage) { self.page = page }

        /// Only normal, encrypted web pages: a shop can't open other apps from here.
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            let isMain = action.targetFrame?.isMainFrame ?? true
            let safe = action.request.url.flatMap(LinkPolicy.safe) != nil
            return !isMain || (safe && action.request.url?.scheme == "https") ? .allow : .cancel
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) { page.state = .loading }
        func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { page.state = .ready }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }

        private func failed(_ error: Error) {
            // Switching to another shop stops the page before it: that isn't a problem.
            let code = (error as NSError).code
            guard code != NSURLErrorCancelled, code != 102 else { return }
            page.state = .failed
        }
    }
}
