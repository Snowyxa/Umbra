import SwiftUI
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

/// Everything you still need: the name on the shelf, and which shops usually have it. Works offline.
struct ShoppingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""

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

                    if kitchen.shopping.isEmpty {
                        VStack(spacing: 10) {
                            AvatarPicture().frame(width: 84, height: 84)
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
                        Text("What these shops usually sell, not today's stock.")
                            .font(.umbraWide(12, .medium)).foregroundStyle(Theme.mist)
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
                VStack(alignment: .leading, spacing: 3) {
                    (Text(item.amountText.isEmpty ? "" : item.amountText + " ").font(.umbraWide(15)) + Text(item.name).font(.umbraWide(15, .medium)))
                        .foregroundStyle(item.done ? Theme.mist : Theme.paper)
                        .strikethrough(item.done, color: Theme.mist)
                    if !item.done { WhereToFind(name: item.name) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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

/// "Colruyt · Albert Heijn · ALDI": the shops that usually have it.
struct WhereToFind: View {
    let name: String

    var body: some View {
        let shops = Shop.usuallySelling(name)
        Text(shops.isEmpty ? "Not sure which shop" : shops.map(\.title).joined(separator: " · "))
            .font(.umbraWide(12, .medium))
            .foregroundStyle(shops.isEmpty ? Theme.mist.opacity(0.7) : Theme.mist)
            .accessibilityIdentifier("shops-\(name)")
    }
}
