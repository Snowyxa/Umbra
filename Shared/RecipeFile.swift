import Foundation
import RecipeKit

/// Saved recipes, photos and eaten meals, kept as plain files in the shared folder.
/// The app and the Share extension can both write, so every change is a coordinated
/// read → change → write (two processes never overwrite each other).
struct RecipeFile: Sendable {
    let folder: URL

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
    }

    static var shared: RecipeFile { RecipeFile(folder: SharedContainer.folder(named: "Kitchen")) }

    var recipesURL: URL { folder.appendingPathComponent("recipes.json") }
    var mealsURL: URL { folder.appendingPathComponent("meals.json") }
    var foldersURL: URL { folder.appendingPathComponent("folders.json") }
    /// Links from the Share sheet that still have to become recipes.
    var inbox: ShareInbox { ShareInbox(folder: folder.appendingPathComponent("Inbox", isDirectory: true)) }
    var imagesFolder: URL { folder.appendingPathComponent("Images", isDirectory: true) }

    // MARK: Recipes

    func recipes() -> [Recipe] { read([Recipe].self, at: recipesURL) ?? [] }

    func updateRecipes(_ change: (inout [Recipe]) -> Void) {
        update([Recipe].self, at: recipesURL, empty: [], change)
    }

    // MARK: Folders

    func folders() -> [RecipeFolder] { read([RecipeFolder].self, at: foldersURL) ?? [] }

    func updateFolders(_ change: (inout [RecipeFolder]) -> Void) {
        update([RecipeFolder].self, at: foldersURL, empty: [], change)
    }

    // MARK: Meals

    func meals() -> [MealEntry] { read([MealEntry].self, at: mealsURL) ?? [] }

    func updateMeals(_ change: (inout [MealEntry]) -> Void) {
        update([MealEntry].self, at: mealsURL, empty: [], change)
    }

    // MARK: Shopping list

    var shoppingURL: URL { folder.appendingPathComponent("shopping.json") }

    func shopping() -> [ShoppingItem] { read([ShoppingItem].self, at: shoppingURL) ?? [] }

    func updateShopping(_ change: (inout [ShoppingItem]) -> Void) {
        update([ShoppingItem].self, at: shoppingURL, empty: [], change)
    }

    // MARK: Images

    /// Saves a photo and returns its file name. Downloaded once, because social links expire.
    func saveImage(_ data: Data) -> String? {
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: imageURL(name), options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    func imageURL(_ name: String) -> URL { imagesFolder.appendingPathComponent(name) }

    func removeImages(of recipe: Recipe) {
        for name in [recipe.imageFile, recipe.creatorAvatarFile].compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: imageURL(name))
        }
    }

    /// Recipes, folders and meals saved before the shared folder was found move over, once.
    func adopt(_ oldFolder: URL) {
        let files = FileManager.default
        guard oldFolder.standardizedFileURL != folder.standardizedFileURL,
              files.fileExists(atPath: oldFolder.appendingPathComponent("recipes.json").path) else { return }
        let old = RecipeFile(folder: oldFolder)
        let recipes = old.recipes(), folders = old.folders(), meals = old.meals()
        updateRecipes { all in
            let known = Set(all.map(\.id))
            all += recipes.filter { !known.contains($0.id) }
        }
        updateFolders { all in
            let known = Set(all.map(\.id))
            all += folders.filter { !known.contains($0.id) }
        }
        updateMeals { all in
            let known = Set(all.map(\.id))
            all += meals.filter { !known.contains($0.id) }
        }
        for name in (try? files.contentsOfDirectory(atPath: old.imagesFolder.path)) ?? [] where !files.fileExists(atPath: imageURL(name).path) {
            try? files.copyItem(at: old.imageURL(name), to: imageURL(name))
        }
        // Kept under another name instead of deleted, in case anything was missed.
        let done = oldFolder.deletingLastPathComponent().appendingPathComponent(oldFolder.lastPathComponent + "-moved")
        try? files.removeItem(at: done)
        try? files.moveItem(at: oldFolder, to: done)
    }

    func eraseAll() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: imagesFolder, withIntermediateDirectories: true)
    }

    // MARK: Coordinated file access

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// Reads a list. Entries that can't be read are skipped, never the whole list.
    private func read<Element: Decodable>(_ type: [Element].Type, at url: URL) -> [Element]? {
        var result: [Element]?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { url in
            guard let data = try? Data(contentsOf: url) else { return }
            result = try? Self.decoder.decode(LossyList<Element>.self, from: data).elements
        }
        return result
    }

    private func update<Element: Codable>(_ type: [Element].Type, at url: URL, empty: [Element], _ change: (inout [Element]) -> Void) {
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: nil) { url in
            var value = empty
            if let data = try? Data(contentsOf: url) {
                let list = try? Self.decoder.decode(LossyList<Element>.self, from: data)
                value = list?.elements ?? empty
                // Something in the file couldn't be read: keep a copy before writing over it.
                if list == nil || (list?.skipped ?? 0) > 0 {
                    let copy = url.deletingPathExtension().appendingPathExtension("unreadable.json")
                    try? data.write(to: copy, options: .atomic)
                }
            }
            change(&value)
            if let data = try? Self.encoder.encode(value) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
