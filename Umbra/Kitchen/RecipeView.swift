import SwiftUI
import RecipeKit
#if canImport(Translation)
import Translation
#endif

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
    @State private var renaming = false
    @State private var newName = ""
    @State private var justAte = false
    @State private var rereading = false
    /// Remembered across recipes: once you switch to Dutch names, every recipe opens in Dutch.
    @AppStorage("umbra.kitchen.dutchNames") private var dutchNames = false

    enum Tab: String, CaseIterable { case ingredients = "Ingredients", directions = "Directions", shopping = "Shopping" }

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

                    TabPicker(tabs: Tab.allCases.filter { $0 != .shopping || model.settings.shoppingEnabled }, selection: $tab)

                    switch tab {
                    case .ingredients:
                        IngredientsPanel(
                            recipe: recipe, people: people, multiplier: multiplier,
                            system: $system, checked: $checked,
                            dutch: $dutchNames, showLanguage: model.settings.dutchNamesEnabled,
                            changePeople: { servings = max(1, min(99, people + $0)) }
                        )
                    case .directions:
                        DirectionsPanel(recipe: recipe)
                    case .shopping:
                        RecipeShoppingPanel(recipe: recipe.scaled(to: people))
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
        .hidesBarOnScroll()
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
        .alert("Rename recipe", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.kitchen.rename(recipe, to: newName) }
        }
    }

    // MARK: Photo with buttons on top

    private func hero(_ recipe: Recipe) -> some View {
        RecipePhoto(url: model.kitchen.imageURL(recipe.imageFile), category: recipe.category, pixels: 2400)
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
                            newName = recipe.title
                            renaming = true
                        } label: {
                            Label("Rename", systemImage: "pencil")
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
                        if let url = recipe.sourceURL.flatMap(URL.init(string:)).flatMap(LinkPolicy.safe) { openURL(url) }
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
    @Environment(AppModel.self) private var model
    let recipe: Recipe
    let people: Int
    let multiplier: Double
    @Binding var system: UnitSystem
    @Binding var checked: Set<UUID>
    @Binding var dutch: Bool
    let showLanguage: Bool
    let changePeople: (Int) -> Void
    /// Dutch names Apple's translator found for words the built-in list doesn't know.
    @State private var translated: [String: String] = DutchCache.names

    private var inDutch: Bool { showLanguage && dutch }

    /// The Dutch name for a line: the on-device AI's (saved with the recipe), then a known exact name,
    /// then Apple's translator, else the English.
    private func dutchName(_ item: Ingredient) -> String? {
        item.dutchName ?? DutchNames.translate(item.name) ?? translated[item.name.lowercased()]
    }

    /// Names nothing else could do, for Apple's translator. Empty while the AI is still working on this recipe.
    private var unknownNames: [String] {
        // With the on-device AI, wait for it; only lines it couldn't name go to the translator.
        if RecipeAI.dutchNamer != nil, !model.kitchen.triedDutch(recipe.id) || model.kitchen.namingInDutch.contains(recipe.id) {
            return []
        }
        return Array(Set(recipe.ingredients.filter { $0.dutchName == nil }.map { $0.name.lowercased() }
            .filter { DutchNames.translate($0) == nil && translated[$0] == nil && !$0.isEmpty })).sorted()
    }

    var body: some View {
        let grouped = IngredientGrouper.sections(for: recipe)
        return panel(grouped.sections, guessed: grouped.guessed)
            .task(id: inDutch) {
                if inDutch { await model.kitchen.addDutchNames(recipe.id) }
            }
            .modifier(AppleDutchTranslation(active: inDutch, names: unknownNames) { found in
                translated.merge(found) { _, new in new }
                DutchCache.names.merge(found) { _, new in new }
            })
    }

    private func panel(_ sections: [IngredientSection], guessed: Bool) -> some View {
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

                if showLanguage {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { dutch.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text("EN").foregroundStyle(dutch ? Theme.mist : Theme.paper)
                            Text("|").foregroundStyle(Theme.hairline)
                            Text("NL").foregroundStyle(dutch ? Theme.paper : Theme.mist)
                        }
                        .font(.umbraWide(13, .semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(dutch ? "Ingredient names in Dutch" : "Ingredient names in English")
                    .accessibilityHint("Switches the ingredient names between English and Dutch")
                    .accessibilityIdentifier("ingredientLanguage")
                }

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

            if recipe.ingredients.isEmpty {
                Text("No ingredients were found. Tap ••• and Read recipe again.")
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }

            ForEach(sections) { section in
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
                            dutchName: inDutch ? dutchName(item) : nil,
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

            if inDutch, model.kitchen.namingInDutch.contains(recipe.id) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(Theme.mist)
                    Text("Finding the Dutch shop names…")
                        .font(.umbraWide(12, .medium))
                        .foregroundStyle(Theme.mist)
                }
                .accessibilityIdentifier("dutchNaming")
            }

            if guessed {
                Text("Grouped by Umbra from the steps.")
                    .font(.umbraWide(12, .medium))
                    .foregroundStyle(Theme.mist)
                    .accessibilityIdentifier("groupedHint")
            }
        }
    }
}

/// Dutch names from Apple's translator, kept while the app is open so recipes don't translate twice.
@MainActor
enum DutchCache {
    static var names: [String: String] = [:]
}

/// Asks Apple's on-device translator (iOS 18+) for ingredient names the shop-word list doesn't know.
/// The first time, iOS may ask to download Dutch. Older iOS just keeps the English for those.
private struct AppleDutchTranslation: ViewModifier {
    let active: Bool
    let names: [String]
    let found: ([String: String]) -> Void

    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(iOS 18.0, *) {
            if active, !names.isEmpty, !ProcessInfo.processInfo.arguments.contains("-UITests") {
                content.translationTask(source: Locale.Language(identifier: "en"), target: Locale.Language(identifier: "nl")) { session in
                let requests = names.map { TranslationSession.Request(sourceText: $0, clientIdentifier: $0) }
                guard let responses = try? await session.translations(from: requests) else { return }
                var result: [String: String] = [:]
                for response in responses {
                    guard let key = response.clientIdentifier else { continue }
                    let text = response.targetText.trimmingCharacters(in: .whitespaces)
                    if !text.isEmpty, text.lowercased() != key { result[key] = text.lowercased() }
                }
                await MainActor.run { found(result) }
            }
            } else {
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private struct IngredientRow: View {
    let item: Ingredient
    let multiplier: Double
    let system: UnitSystem
    /// Set when showing Dutch: the shop name. Nil shows the English as written.
    let dutchName: String?
    let done: Bool
    let toggle: () -> Void

    var body: some View {
        let shown = item.display(multiplier: multiplier, system: system)
        let name = dutchName.map { dutch in
            (item.note?.isEmpty == false) ? dutch + ", " + (item.note ?? "") : dutch
        } ?? shown.name
        Button(action: toggle) {
            HStack(spacing: 14) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(done ? Theme.accent : Theme.hairline)
                VStack(alignment: .leading, spacing: 2) {
                    (Text(shown.amount.isEmpty ? "" : shown.amount + " ").font(.umbraWide(15, .bold))
                     + Text(name).font(.umbraWide(15, .medium)))
                        .foregroundStyle(done ? Theme.mist : Theme.paper)
                        .strikethrough(done, color: Theme.mist)
                        .multilineTextAlignment(.leading)
                        .contentTransition(.numericText())
                    // The English underneath, small, so you can still check what it was.
                    if let dutchName, dutchName.lowercased() != item.name.lowercased() {
                        Text(item.name)
                            .font(.umbraWide(12, .medium))
                            .foregroundStyle(Theme.mist)
                            .accessibilityLabel("English: \(item.name)")
                    }
                }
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
            if !recipe.steps.isEmpty {
                StepsText(recipe: recipe)
                    .padding(.vertical, 16)
            }
        }
    }
}

/// All steps in one text you can select, like on a web page: hold, drag over as many steps as you want, copy.
/// SwiftUI's own selectable text only copies a whole block, so this is iOS's text view.
private struct StepsText: UIViewRepresentable {
    let recipe: Recipe
    /// Read here, so the text follows the text size you set in iOS.
    @Environment(\.dynamicTypeSize) private var textSize

    func makeUIView(context: Context) -> CopyableSteps {
        let view = CopyableSteps()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.accessibilityIdentifier = "directions"
        return view
    }

    func updateUIView(_ view: CopyableSteps, context: Context) {
        _ = textSize
        let text = steps
        // Setting the same text again would drop your selection.
        if view.shown != text { view.shown = text; view.attributedText = text }
        view.tintColor = UIColor(Theme.accent)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: CopyableSteps, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite else { return nil }
        return CGSize(width: width, height: ceil(uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
    }

    /// Ingredient words in the accent colour, so you can see what goes in at each step.
    private var steps: NSAttributedString {
        let body = UIFont(name: "Montserrat-Medium", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: body)
        let numberFont = UIFont.systemFont(ofSize: 24, weight: .bold, width: .condensed)
        let paper = UIColor(Theme.paper), accent = UIColor(Theme.accent)
        // The number, then the text lined up next to it.
        let lines = NSMutableParagraphStyle()
        lines.headIndent = 42
        lines.tabStops = [NSTextTab(textAlignment: .left, location: 42)]
        lines.lineSpacing = 4
        lines.paragraphSpacing = 26

        let all = NSMutableAttributedString()
        for (index, step) in recipe.steps.enumerated() {
            if index > 0 { all.append(NSAttributedString(string: "\n", attributes: [.font: font])) }
            all.append(NSAttributedString(string: "\(index + 1)\t", attributes: [.font: numberFont, .foregroundColor: accent]))
            for segment in Highlighter.segments(step: StepText.onePiece(step), ingredients: recipe.ingredients) {
                all.append(NSAttributedString(string: segment.text, attributes: [.font: font, .foregroundColor: segment.isIngredient ? accent : paper]))
            }
        }
        all.addAttribute(.paragraphStyle, value: lines, range: NSRange(location: 0, length: all.length))
        return all
    }
}

/// Copies plain text with "1." in front of each step.
private final class CopyableSteps: UITextView {
    /// What was set. iOS changes details in `attributedText`, so that one can't be compared.
    var shown: NSAttributedString?

    override func copy(_ sender: Any?) {
        guard let range = selectedTextRange, let selected = text(in: range), !selected.isEmpty else { return }
        UIPasteboard.general.string = StepText.forCopying(selected)
    }
}

// MARK: - Small parts

private struct TabPicker: View {
    let tabs: [RecipeView.Tab]
    @Binding var selection: RecipeView.Tab
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 20) {
            ForEach(tabs, id: \.self) { tab in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = tab }
                } label: {
                    VStack(spacing: 8) {
                        Text(tab.rawValue.uppercased())
                            .font(.umbraWide(12))
                            .tracking(1)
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
    var tint: Color = Theme.paper

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint)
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
            CircleIcon(symbol: symbol, tint: Theme.accent)
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
