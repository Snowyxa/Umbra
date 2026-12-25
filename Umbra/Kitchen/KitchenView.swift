import ImageIO
import SwiftUI
import RecipeKit

/// The Kitchen tab: your recipe box. Search, folders, and a grid of saved recipes.
struct KitchenView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var folder: Folder = .all
    @State private var adding = false
    @State private var shopping = false
    @State private var path: [Recipe.ID] = []
    @State private var naming: FolderNaming?
    @State private var folderName = ""
    @State private var toast: String?
    @State private var drops = 0

    enum Folder: Hashable {
        case all, favorites
        case custom(RecipeFolder.ID)
    }

    /// The new-folder or rename dialog.
    enum FolderNaming: Identifiable {
        case new
        case rename(RecipeFolder)
        var id: String {
            switch self {
            case .new: return "new"
            case .rename(let folder): return folder.id.uuidString
            }
        }
    }

    var body: some View {
        let kitchen = model.kitchen

        NavigationStack(path: $path) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20, pinnedViews: .sectionHeaders) {
                    header
                    SearchField(text: $query)
                    if !kitchen.incoming.isEmpty { IncomingRecipes() }

                    Section {
                        let shown = filtered(kitchen.recipes)
                        if kitchen.recipes.isEmpty, !kitchen.incoming.isEmpty {
                            EmptyView()
                        } else if kitchen.recipes.isEmpty {
                            EmptyKitchen { adding = true }
                        } else if shown.isEmpty {
                            Text(query.isEmpty ? "Nothing here yet. Hold a recipe and drag it onto this folder." : "No recipes match “\(query)”.")
                                .multilineTextAlignment(.center)
                                .font(.umbraWide(14, .medium))
                                .foregroundStyle(Theme.mist)
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            RecipeGrid(recipes: shown)
                        }
                    } header: {
                        if !kitchen.recipes.isEmpty {
                            FolderChips(chips: chips(kitchen), selection: $folder, onDrop: drop,
                                        onAdd: { folderName = ""; naming = .new },
                                        onRename: { folderName = $0.name; naming = .rename($0) },
                                        onDelete: deleteFolder)
                                .padding(.vertical, 8)
                                .background(Theme.ink.padding(.horizontal, -20))
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .hidesBarOnScroll()
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: model.tabReselected[.kitchen]) { path = [] }
            .navigationDestination(for: Recipe.ID.self) { id in
                RecipeView(recipeID: id)
            }
            .refreshable { await kitchen.importShared() }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Label(toast, systemImage: "folder.fill")
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Theme.cardRaised, in: Capsule())
                    .padding(.bottom, 110)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("folderToast")
            }
        }
        .sensoryFeedback(.success, trigger: drops)
        .alert(namingTitle, isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Name", text: $folderName)
                .accessibilityIdentifier("folderName")
            Button("Cancel", role: .cancel) { naming = nil }
            Button(namingIsNew ? "Create" : "Save") { saveFolderName() }
                .accessibilityIdentifier("saveFolder")
        }
        // A shared recipe came in: show it, whatever folder or search was open.
        .onChange(of: kitchen.lastArrived) { _, arrived in
            guard arrived != nil else { return }
            query = ""
            withAnimation(.snappy) { folder = .all }
        }
        .onChange(of: kitchen.folders) { _, folders in
            if case .custom(let id) = folder, !folders.contains(where: { $0.id == id }) { folder = .all }
        }
        .fullScreenCover(isPresented: $shopping) { ShoppingView() }
        .fullScreenCover(isPresented: $adding) {
            AddRecipeView { recipe in
                adding = false
                path = [recipe.id]
            }
        }
    }

    private var header: some View {
        ZStack {
            Text("KITCHEN")
                .font(.umbraWide(14))
                .tracking(1.6)
                .foregroundStyle(Theme.paper)
            HStack {
                if model.settings.shoppingEnabled {
                    Button { shopping = true } label: {
                        Image(systemName: "cart")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                            .overlay(alignment: .topTrailing) {
                                if model.kitchen.toBuy > 0 {
                                    Text("\(model.kitchen.toBuy)")
                                        .font(.umbraWide(10))
                                        .foregroundStyle(Theme.ink)
                                        .padding(.horizontal, 5)
                                        .frame(minWidth: 17, minHeight: 17)
                                        .background(Theme.paper, in: Capsule())
                                        .contentTransition(.numericText())
                                }
                            }
                    }
                    .accessibilityLabel("Shopping list, \(model.kitchen.toBuy) to buy")
                    .accessibilityIdentifier("openShopping")
                }
                Spacer()
                Button { adding = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Add a recipe")
                .accessibilityIdentifier("addRecipe")
            }
        }
        .padding(.top, 4)
    }

    private func chips(_ kitchen: KitchenModel) -> [FolderChip] {
        var chips = [FolderChip(folder: .all, title: "All", custom: nil)]
        if kitchen.recipes.contains(where: \.isFavorite) {
            chips.append(FolderChip(folder: .favorites, title: "Favourites", custom: nil))
        }
        chips += kitchen.folders.map { FolderChip(folder: .custom($0.id), title: $0.name, custom: $0) }
        return chips
    }

    private func filtered(_ recipes: [Recipe]) -> [Recipe] {
        let inFolder: [Recipe]
        switch folder {
        case .all: inFolder = recipes
        case .favorites: inFolder = recipes.filter(\.isFavorite)
        case .custom(let id): inFolder = recipes.filter { $0.folderID == id }
        }
        return RecipeBox.search(inFolder, query: query)
    }

    // MARK: Folder actions

    /// A recipe was dropped on a chip.
    private func drop(_ id: Recipe.ID, on chip: FolderChip) {
        let kitchen = model.kitchen
        guard let recipe = kitchen.recipe(id: id) else { return }
        withAnimation(.snappy(duration: 0.25)) {
            switch chip.folder {
            case .all:
                kitchen.move(id, to: nil)
                show("Taken out of its folder")
            case .favorites:
                if !recipe.isFavorite { kitchen.toggleFavorite(recipe) }
                show("Added to Favourites")
            case .custom(let folderID):
                kitchen.move(id, to: folderID)
                show("Moved to \(chip.title)")
            }
        }
        drops += 1
    }

    private func show(_ message: String) {
        withAnimation(.snappy) { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation(.snappy) { if toast == message { toast = nil } }
        }
    }

    private var namingIsNew: Bool {
        if case .new = naming { return true }
        return false
    }

    private var namingTitle: String { namingIsNew ? "New folder" : "Rename folder" }

    private func saveFolderName() {
        switch naming {
        case .new:
            if let made = model.kitchen.addFolder(named: folderName) {
                withAnimation(.snappy(duration: 0.2)) { folder = .custom(made.id) }
            }
        case .rename(let existing):
            model.kitchen.rename(existing, to: folderName)
        case nil:
            break
        }
        naming = nil
    }

    private func deleteFolder(_ custom: RecipeFolder) {
        if folder == .custom(custom.id) { folder = .all }
        withAnimation(.snappy(duration: 0.2)) { model.kitchen.delete(custom) }
    }
}

// MARK: - Pieces

/// Links from the Share sheet that are still being read, or that didn't work (with the reason).
private struct IncomingRecipes: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let kitchen = model.kitchen
        VStack(spacing: 10) {
            ForEach(kitchen.incoming) { item in
                let isReading = kitchen.reading == item.id || (item.problem == nil && item.isWaiting)
                HStack(spacing: 14) {
                    if isReading {
                        ProgressView().tint(Theme.accent).frame(width: 24)
                    } else {
                        Image(systemName: "exclamationmark.circle").font(.system(size: 20)).foregroundStyle(Theme.amber).frame(width: 24)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(isReading ? "Reading your \(item.source) recipe…" : "Couldn't save from \(item.source)")
                            .font(.umbraWide(14, .semibold))
                            .foregroundStyle(Theme.paper)
                        if !isReading, let problem = item.problem {
                            Text(problem).font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 6)
                    if !isReading {
                        Button("Retry") { Task { await kitchen.retry(item) } }
                            .font(.umbraWide(13, .semibold))
                            .foregroundStyle(Theme.accent)
                            .buttonStyle(.plain)
                        Button { withAnimation(.snappy) { kitchen.dismiss(item) } } label: {
                            Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.mist)
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .animation(.snappy, value: kitchen.incoming)
        .accessibilityIdentifier("incomingRecipes")
    }
}

private struct SearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Theme.mist)
            TextField("", text: $text, prompt: Text("Search recipes").foregroundStyle(Theme.mist))
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.paper)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("recipeSearch")
            if !text.isEmpty {
                Button {
                    text = ""
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.mist)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 46)
        .background(Theme.card, in: Capsule())
    }
}

struct FolderChip: Hashable {
    let folder: KitchenView.Folder
    let title: String
    /// Set for folders you made, which can be renamed and deleted.
    let custom: RecipeFolder?
}

/// All, Favourites and your own folders, with a + to make a new one.
/// Hold a recipe and drop it on a chip to move it there.
private struct FolderChips: View {
    let chips: [FolderChip]
    @Binding var selection: KitchenView.Folder
    let onDrop: (Recipe.ID, FolderChip) -> Void
    let onAdd: () -> Void
    let onRename: (RecipeFolder) -> Void
    let onDelete: (RecipeFolder) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.self) { chip in
                    ChipButton(chip: chip, selected: chip.folder == selection,
                               select: { withAnimation(.snappy(duration: 0.2)) { selection = chip.folder } },
                               drop: { onDrop($0, chip) })
                        .contextMenu {
                            if let custom = chip.custom {
                                Button { onRename(custom) } label: { Label("Rename", systemImage: "pencil") }
                                Button(role: .destructive) { onDelete(custom) } label: { Label("Delete folder", systemImage: "trash") }
                            }
                        }
                        .transition(.scale.combined(with: .opacity))
                }
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(Theme.accent.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New folder")
                .accessibilityIdentifier("addFolder")
            }
            .animation(.snappy(duration: 0.25), value: chips)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

private struct ChipButton: View {
    let chip: FolderChip
    let selected: Bool
    let select: () -> Void
    let drop: (Recipe.ID) -> Void
    @State private var targeted = false

    var body: some View {
        Button(action: select) {
            Text(chip.title)
                .font(.umbraWide(13, .semibold))
                .foregroundStyle(selected || targeted ? Theme.ink : Theme.paper)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(targeted ? Theme.accent : (selected ? Theme.paper : Theme.card), in: Capsule())
                .scaleEffect(targeted ? 1.12 : 1)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: targeted)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("folder-\(chip.title)")
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            drop(id)
            return true
        } isTargeted: { targeted = $0 }
    }
}

private struct RecipeGrid: View {
    @Environment(AppModel.self) private var model
    let recipes: [Recipe]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 22) {
            ForEach(recipes) { recipe in
                NavigationLink(value: recipe.id) {
                    RecipeTile(recipe: recipe)
                }
                .buttonStyle(.plain)
                .draggable(recipe.id.uuidString) {
                    // The preview is drawn outside the app's view tree, so it gets plain values, not the environment.
                    DragPreview(url: model.kitchen.imageURL(recipe.imageFile), category: recipe.category)
                }
                .accessibilityIdentifier("recipe-\(recipe.title)")
            }
        }
    }
}

private struct RecipeTile: View {
    @Environment(AppModel.self) private var model
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RecipePhoto(url: model.kitchen.imageURL(recipe.imageFile), category: recipe.category)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    CreatorAvatar(url: model.kitchen.imageURL(recipe.creatorAvatarFile), name: recipe.creatorHandle, size: 34)
                        .padding(10)
                }
                .overlay(alignment: .topTrailing) {
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.accent)
                            .padding(7)
                            .background(.ultraThinMaterial, in: Circle())
                            .padding(8)
                    }
                }

            Text(recipe.title)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Theme.paper)
                .lineLimit(1)
                .padding(.top, 10)
            if !recipe.creatorHandle.isEmpty {
                Text("@" + recipe.creatorHandle)
                    .font(.umbraWide(12, .medium))
                    .foregroundStyle(Theme.mist)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
        }
        .contentShape(Rectangle())
    }
}

/// What follows your finger while you drag a recipe to a folder.
/// No @Environment here: drag previews don't get it, and reading it crashes the app.
private struct DragPreview: View {
    let url: URL?
    let category: RecipeCategory

    var body: some View {
        RecipePhoto(url: url, category: category)
            .frame(width: 96, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.accent, lineWidth: 2))
    }
}

/// Saved photos, opened once at the size the screen needs and kept while there's memory for them.
@MainActor
private enum PhotoCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 80_000_000
        return cache
    }()

    static func photo(_ url: URL?, pixels: Int) -> UIImage? {
        guard let url else { return nil }
        let key = "\(url.path)|\(pixels)" as NSString
        if let known = cache.object(forKey: key) { return known }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let small = Photo.read(source, pixels: pixels) else { return nil }
        let photo = UIImage(cgImage: small)
        cache.setObject(photo, forKey: key, cost: small.bytesPerRow * small.height)
        return photo
    }
}

/// The saved photo, or a quiet placeholder with the folder's symbol.
struct RecipePhoto: View {
    let url: URL?
    let category: RecipeCategory
    /// Enough for a tile. The big photo on the recipe page asks for more.
    var pixels = 1200

    var body: some View {
        Color.clear
            .overlay {
                if let image = PhotoCache.photo(url, pixels: pixels) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.cardRaised, Theme.card], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: category.symbol)
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(Theme.accent.opacity(0.8))
                    }
                }
            }
            .clipped()
    }
}

/// The creator's picture, or their first letter.
struct CreatorAvatar: View {
    let url: URL?
    let name: String
    let size: CGFloat

    var body: some View {
        ZStack {
            if let image = PhotoCache.photo(url, pixels: 240) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Theme.cardRaised
                Text(name.first.map { String($0).uppercased() } ?? "·")
                    .font(.umbraWide(size * 0.42))
                    .foregroundStyle(Theme.paper)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Theme.ink, lineWidth: 2))
    }
}

private struct EmptyKitchen: View {
    let add: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "fork.knife")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.accent)
            Text("Your recipe box is empty")
                .font(.umbraWide(18))
                .foregroundStyle(Theme.paper)
            VStack(alignment: .leading, spacing: 10) {
                StepLine(number: 1, text: "Open a recipe on Instagram, TikTok or YouTube")
                StepLine(number: 2, text: "Tap Share, then Umbra")
                StepLine(number: 3, text: "It lands here, ingredients and steps ready")
            }
            Button(action: add) {
                Text("PASTE A LINK")
                    .font(.umbraWide(13))
                    .tracking(1.4)
                    .foregroundStyle(Theme.paper)
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .overlay(Capsule().stroke(Theme.accent, lineWidth: 1))
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private struct StepLine: View {
        let number: Int
        let text: String

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(number)")
                    .font(.umbraNumber(15))
                    .foregroundStyle(Theme.accent)
                Text(text)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }
        }
    }
}
