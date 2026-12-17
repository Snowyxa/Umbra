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

    private func read<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        var result: T?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { url in
            guard let data = try? Data(contentsOf: url) else { return }
            result = try? Self.decoder.decode(T.self, from: data)
        }
        return result
    }

    private func update<T: Codable>(_ type: T.Type, at url: URL, empty: T, _ change: (inout T) -> Void) {
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: nil) { url in
            var value = (try? Data(contentsOf: url)).flatMap { try? Self.decoder.decode(T.self, from: $0) } ?? empty
            change(&value)
            if let data = try? Self.encoder.encode(value) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}
