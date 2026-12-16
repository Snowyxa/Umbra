import SwiftUI
import RecipeKit

/// The Kitchen tab: your recipe box. Search, folders, and a grid of saved recipes.
struct KitchenView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var folder: Folder = .all
    @State private var adding = false
    @State private var path: [Recipe.ID] = []

    enum Folder: Hashable {
        case all, favorites
        case category(RecipeCategory)

        var title: String {
            switch self {
            case .all: return "All"
            case .favorites: return "Favourites"
            case .category(let category): return category.title
            }
        }
    }

    var body: some View {
        let kitchen = model.kitchen

        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    SearchField(text: $query)
                    if !kitchen.recipes.isEmpty {
                        FolderChips(folders: folders(kitchen.recipes), selection: $folder)
                    }

                    let shown = filtered(kitchen.recipes)
                    if kitchen.recipes.isEmpty {
                        EmptyKitchen { adding = true }
                    } else if shown.isEmpty {
                        Text("No recipes match “\(query)”.")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    } else {
                        RecipeGrid(recipes: shown)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.immediately)
            .background(Theme.ink.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Recipe.ID.self) { id in
                RecipeView(recipeID: id)
            }
            .refreshable { kitchen.reload() }
        }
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
                Spacer()
                Button { adding = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(Theme.violet)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Add a recipe")
                .accessibilityIdentifier("addRecipe")
            }
        }
        .padding(.top, 4)
    }

    private func folders(_ recipes: [Recipe]) -> [Folder] {
        var folders: [Folder] = [.all]
        if recipes.contains(where: \.isFavorite) { folders.append(.favorites) }
        folders += RecipeBox.categories(in: recipes).map(Folder.category)
        return folders
    }

    private func filtered(_ recipes: [Recipe]) -> [Recipe] {
        let inFolder: [Recipe]
        switch folder {
        case .all: inFolder = recipes
        case .favorites: inFolder = recipes.filter(\.isFavorite)
        case .category(let category): inFolder = recipes.filter { $0.category == category }
        }
        return RecipeBox.search(inFolder, query: query)
    }
}

// MARK: - Pieces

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

private struct FolderChips: View {
    let folders: [KitchenView.Folder]
    @Binding var selection: KitchenView.Folder

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(folders, id: \.self) { folder in
                    let selected = folder == selection
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { selection = folder }
                    } label: {
                        Text(folder.title)
                            .font(.umbraWide(13, .semibold))
                            .foregroundStyle(selected ? Theme.ink : Theme.paper)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(selected ? Theme.paper : Theme.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("folder-\(folder.title)")
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }
}

private struct RecipeGrid: View {
    let recipes: [Recipe]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 22) {
            ForEach(recipes) { recipe in
                NavigationLink(value: recipe.id) {
                    RecipeTile(recipe: recipe)
                }
                .buttonStyle(.plain)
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
                            .foregroundStyle(Theme.violet)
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

/// The saved photo, or a quiet placeholder with the folder's symbol.
struct RecipePhoto: View {
    let url: URL?
    let category: RecipeCategory

    var body: some View {
        Color.clear
            .overlay {
                if let url, let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(colors: [Theme.cardRaised, Theme.card], startPoint: .topLeading, endPoint: .bottomTrailing)
                        Image(systemName: category.symbol)
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(Theme.violet.opacity(0.8))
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
            if let url, let image = UIImage(contentsOfFile: url.path) {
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
                .foregroundStyle(Theme.violet)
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
                    .overlay(Capsule().stroke(Theme.violet, lineWidth: 1))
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
                    .foregroundStyle(Theme.violet)
                Text(text)
                    .font(.umbraWide(14, .medium))
                    .foregroundStyle(Theme.mist)
            }
        }
    }
}
