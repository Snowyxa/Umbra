import SwiftUI
import RecipeKit

/// One recipe: photo, creator, times, then Ingredients | Directions.
struct RecipeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let recipeID: Recipe.ID

    @State private var tab: Tab = .ingredients
    @State private var servings = 0
    @State private var system: UnitSystem = .original
    @State private var checked: Set<UUID> = []
    @State private var confirmDelete = false
    @State private var justAte = false
    @State private var rereading = false

    enum Tab: String, CaseIterable { case ingredients = "Ingredients", directions = "Directions" }

    var body: some View {
        if let recipe = model.kitchen.recipe(id: recipeID) {
            content(recipe)
        } else {
            Color.clear.onAppear { dismiss() }
        }
    }

    private func content(_ recipe: Recipe) -> some View {
        let people = servings == 0 ? recipe.servings : servings
        let multiplier = Double(people) / Double(max(recipe.servings, 1))

        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero(recipe)

                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(recipe.title)
                            .font(.umbraWide(26))
                            .foregroundStyle(Theme.paper)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("recipeTitle")
                        Text(timeLine(recipe))
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                    }

                    TabPicker(selection: $tab)

                    switch tab {
                    case .ingredients:
                        IngredientsPanel(
                            recipe: recipe, people: people, multiplier: multiplier,
                            system: $system, checked: $checked,
                            changePeople: { servings = max(1, min(99, people + $0)) }
                        )
                    case .directions:
                        DirectionsPanel(recipe: recipe)
                    }

                    AteButton(done: justAte || model.kitchen.ateToday(recipe)) {
                        model.kitchen.logMeal(recipe, servings: multiplier)
                        withAnimation(.snappy) { justAte = true }
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
                .padding(.bottom, 40)
            }
        }
        .scrollIndicators(.hidden)
        .overlay {
            if rereading {
                ProgressView("Reading the recipe…")
                    .tint(Theme.paper)
                    .foregroundStyle(Theme.paper)
                    .padding(22)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .ignoresSafeArea(edges: .top)
        .background(Theme.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this recipe?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                model.kitchen.delete(recipe)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Photo with buttons on top

    private func hero(_ recipe: Recipe) -> some View {
        RecipePhoto(url: model.kitchen.imageURL(recipe.imageFile), category: recipe.category)
            .frame(height: 400)
            .frame(maxWidth: .infinity)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.45), .clear, .clear, Theme.ink], startPoint: .top, endPoint: .bottom)
            }
            .overlay(alignment: .top) {
                HStack {
                    CircleButton(symbol: "chevron.left", label: "Back", id: "closeRecipe") { dismiss() }
                    Spacer()
                    if let url = recipe.sourceURL.flatMap(URL.init(string:)) {
                        ShareLink(item: url) {
                            CircleIcon(symbol: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share")
                    }
                    Menu {
                        Button {
                            model.kitchen.toggleFavorite(recipe)
                        } label: {
                            Label(recipe.isFavorite ? "Remove from favourites" : "Add to favourites",
                                  systemImage: recipe.isFavorite ? "heart.slash" : "heart")
                        }
                        Menu {
                            Button {
                                model.kitchen.move(recipe.id, to: nil)
                            } label: {
                                if recipe.folderID == nil { Label("No folder", systemImage: "checkmark") } else { Text("No folder") }
                            }
                            ForEach(model.kitchen.folders) { folder in
                                Button {
                                    model.kitchen.move(recipe.id, to: folder.id)
                                } label: {
                                    if folder.id == recipe.folderID {
                                        Label(folder.name, systemImage: "checkmark")
                                    } else {
                                        Text(folder.name)
                                    }
                                }
                            }
                        } label: {
                            Label("Move to folder", systemImage: "folder")
                        }
                        Button {
                            Task {
                                rereading = true
                                await model.kitchen.reread(recipe)
                                rereading = false
                            }
                        } label: {
                            Label("Read recipe again", systemImage: "arrow.clockwise")
                        }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        CircleIcon(symbol: "ellipsis")
                    }
                    .accessibilityLabel("More")
                    .accessibilityIdentifier("recipeMore")
                }
                .padding(.horizontal, 16)
                .padding(.top, 58)
            }
            .overlay(alignment: .bottomLeading) {
                if !recipe.creatorHandle.isEmpty {
                    Button {
                        if let url = recipe.sourceURL.flatMap(URL.init(string:)) { openURL(url) }
                    } label: {
                        HStack(spacing: 8) {
                            CreatorAvatar(url: model.kitchen.imageURL(recipe.creatorAvatarFile), name: recipe.creatorHandle, size: 30)
                            Text("@" + recipe.creatorHandle)
                                .font(.umbraWide(14, .semibold))
                                .foregroundStyle(Theme.paper)
                                .lineLimit(1)
                            Image(systemName: "play.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.accent)
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 14)
                        .frame(height: 38)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open the original post by \(recipe.creatorHandle)")
                    .accessibilityIdentifier("creatorPill")
                    .padding(.horizontal, 20)
                }
            }
    }

    private func timeLine(_ recipe: Recipe) -> String {
        func minutes(_ value: Int?) -> String { value.map { "\($0) min" } ?? "–" }
        return "Prep \(minutes(recipe.prepMinutes))   ·   Cook \(minutes(recipe.cookMinutes))"
    }
}

// MARK: - Ingredients

private struct IngredientsPanel: View {
    let recipe: Recipe
    let people: Int
    let multiplier: Double
    @Binding var system: UnitSystem
    @Binding var checked: Set<UUID>
    let changePeople: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    StepButton(symbol: "minus", label: "Fewer servings", id: "servingsDown") { changePeople(-1) }
                    HStack(spacing: 6) {
                        Image(systemName: "person.2.fill").font(.system(size: 13))
                        Text("\(people)")
                            .font(.umbraNumber(18))
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("servingsCount")
                    }
                    .foregroundStyle(Theme.paper)
                    .frame(minWidth: 56)
                    StepButton(symbol: "plus", label: "More servings", id: "servingsUp") { changePeople(1) }
                }
                .padding(4)
                .background(Theme.card, in: Capsule())

                Spacer()

                Menu {
                    Picker("Units", selection: $system) {
                        Text("As written").tag(UnitSystem.original)
                        Text("Metric (g, ml)").tag(UnitSystem.metric)
                        Text("US (cups, oz)").tag(UnitSystem.us)
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 13))
                        Text(system == .original ? "Convert" : (system == .metric ? "Metric" : "US"))
                            .font(.umbraWide(13, .semibold))
                    }
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(Theme.card, in: Capsule())
                }
                .accessibilityIdentifier("convertUnits")
            }

            if recipe.allIngredients.isEmpty {
                Text("No ingredients were found. Tap ••• and Read recipe again.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }

            ForEach(recipe.sections) { section in
                VStack(alignment: .leading, spacing: 0) {
                    if let title = section.title, !title.isEmpty {
                        Text(title.uppercased())
                            .font(.umbraWide(12))
                            .tracking(1.4)
                            .foregroundStyle(Theme.mist)
                            .padding(.bottom, 6)
                    }
                    ForEach(section.items) { item in
                        IngredientRow(
                            item: item, multiplier: multiplier, system: system,
                            done: checked.contains(item.id)
                        ) {
                            if checked.contains(item.id) { checked.remove(item.id) } else { checked.insert(item.id) }
                        }
                        if item.id != section.items.last?.id {
                            Rectangle().fill(Theme.hairline).frame(height: 0.5)
                        }
                    }
                }
            }
        }
    }
}

private struct IngredientRow: View {
    let item: Ingredient
    let multiplier: Double
    let system: UnitSystem
    let done: Bool
    let toggle: () -> Void

    var body: some View {
        let shown = item.display(multiplier: multiplier, system: system)
        Button(action: toggle) {
            HStack(spacing: 14) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(done ? Theme.accent : Theme.hairline)
                (Text(shown.amount.isEmpty ? "" : shown.amount + " ").font(.umbraWide(15, .bold))
                 + Text(shown.name).font(.umbraWide(15, .medium)))
                    .foregroundStyle(done ? Theme.mist : Theme.paper)
                    .strikethrough(done, color: Theme.mist)
                    .multilineTextAlignment(.leading)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Directions

private struct DirectionsPanel: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if recipe.steps.isEmpty {
                Text("No steps were found. Tap the creator to watch the original.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text("\(index + 1)")
                        .font(.umbraNumber(24))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 26, alignment: .leading)
                    highlighted(step)
                        .font(.umbraWide(15, .medium))
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 16)
                .accessibilityIdentifier("step-\(index + 1)")
                if index < recipe.steps.count - 1 {
                    Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 42)
                }
            }
        }
    }

    /// Ingredient words in the accent colour, so you can see what goes in at each step.
    private func highlighted(_ step: String) -> Text {
        Highlighter.segments(step: step, ingredients: recipe.allIngredients).reduce(Text("")) { text, segment in
            text + Text(segment.text).foregroundColor(segment.isIngredient ? Theme.accent : Theme.paper)
        }
    }
}

// MARK: - Small parts

private struct TabPicker: View {
    @Binding var selection: RecipeView.Tab
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 28) {
            ForEach(RecipeView.Tab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                } label: {
                    VStack(spacing: 8) {
                        Text(tab.rawValue.uppercased())
                            .font(.umbraWide(13))
                            .tracking(1.4)
                            .foregroundStyle(selection == tab ? Theme.paper : Theme.mist)
                        ZStack {
                            Capsule().fill(.clear).frame(height: 2)
                            if selection == tab {
                                Capsule().fill(Theme.accent).frame(height: 2)
                                    .matchedGeometryEffect(id: "line", in: underline)
                            }
                        }
                    }
                    .fixedSize()
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab-\(tab.rawValue.lowercased())")
            }
            Spacer()
        }
    }
}

private struct AteButton: View {
    let done: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: done ? "checkmark" : "fork.knife")
                    .font(.system(size: 14, weight: .semibold))
                Text(done ? "ADDED TO TODAY" : "I ATE THIS")
                    .font(.umbraWide(13))
                    .tracking(1.4)
            }
            .foregroundStyle(done ? Theme.accent : Theme.paper)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .overlay(Capsule().stroke(done ? Theme.accent.opacity(0.5) : Theme.accent, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ateThis")
    }
}

private struct StepButton: View {
    let symbol: String
    let label: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.paper)
                .frame(width: 36, height: 36)
                .background(Theme.cardRaised, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

private struct CircleIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.paper)
            .frame(width: 42, height: 42)
            .background(.ultraThinMaterial, in: Circle())
    }
}

private struct CircleButton: View {
    let symbol: String
    let label: String
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 42, height: 42)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
