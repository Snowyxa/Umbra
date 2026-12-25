import Foundation
import RecipeKit

/// Turns a shared link into a saved recipe:
/// find the post → read caption and photo → make a recipe → download the photos → save.
struct RecipeImporter: Sendable {
    enum ImportError: LocalizedError {
        case noLink, unreadable, noRecipe

        var errorDescription: String? {
            switch self {
            case .noLink: return "That doesn't look like a link."
            case .unreadable: return "Couldn't open that post. Check your connection, or that the post is public."
            case .noRecipe: return "Couldn't find a recipe in that post."
            }
        }
    }

    /// Optional smarter caption reader (on-device AI in the app). Returns nil to use the built-in parser.
    typealias Refiner = @Sendable (_ caption: String) async -> RecipeDraft?

    let file: RecipeFile

    /// Imports the first link in `text`. A link that was already saved returns the saved recipe.
    func importRecipe(from text: String) async throws -> Recipe {
        guard let link = LinkResolver.resolve(text) else { throw ImportError.noLink }
        if let existing = surface(link.url.absoluteString) { return existing }

        let source = try await fetch(link)
        // Longer than any real caption: the rest would only make every search slower.
        let caption = String(source.caption.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20_000))

        // The built-in parser is instant, so the recipe is saved straight away.
        // The app can improve it afterwards with on-device AI (KitchenModel.improveRecipes).
        var draft = source.draft
        if draft == nil || draft?.isEmpty == true { draft = CaptionParser.parse(caption) }
        guard let draft, !draft.isEmpty || !caption.isEmpty else { throw ImportError.noRecipe }

        async let photo = download(source.imageURL)
        async let avatar = download(source.avatarURL)
        let imageFile = await photo.flatMap(file.saveImage)
        let avatarFile = await avatar.flatMap(file.saveImage)

        let recipe = RecipeBuilder.make(
            from: draft,
            caption: caption,
            sourceURL: link.url.absoluteString,
            platform: link.platform,
            creatorName: source.creatorName,
            creatorHandle: source.creatorHandle,
            imageFile: imageFile,
            creatorAvatarFile: avatarFile
        )
        file.updateRecipes { $0.insert(recipe, at: 0) }
        return recipe
    }

    /// A post you saved before: moves it to the top of the recipe box, so you see it's there.
    private func surface(_ sourceURL: String) -> Recipe? {
        guard file.recipes().contains(where: { $0.sourceURL == sourceURL }) else { return nil }
        var found: Recipe?
        file.updateRecipes { all in
            guard let index = all.firstIndex(where: { $0.sourceURL == sourceURL }) else { return }
            all[index].savedAt = Date()
            found = all[index]
        }
        return found
    }

    // MARK: Reading the post

    fileprivate struct Source {
        var caption = ""
        var draft: RecipeDraft?
        var creatorName = ""
        var creatorHandle = ""
        var imageURL: URL?
        var avatarURL: URL?
    }

    private func fetch(_ link: SharedLink) async throws -> Source {
        switch link.platform {
        case .instagram:
            guard let embed = link.embedURL else { throw ImportError.unreadable }
            let post = InstagramEmbedExtractor.extract(try await text(at: embed))
            guard !post.caption.isEmpty || post.imageURL != nil else { throw ImportError.unreadable }
            return Source.from(post)
        case .tiktok:
            guard let oEmbed = link.oEmbedURL else { throw ImportError.unreadable }
            let data = try await data(at: oEmbed)
            guard let post = TikTokOEmbed.post(from: data) else { throw ImportError.unreadable }
            return Source.from(post)
        case .youtube:
            let post = YouTubeExtractor.extract(try await text(at: link.url), videoID: link.id)
            return Source.from(post)
        default:
            let html = try await text(at: link.url)
            if let found = JSONLDRecipeExtractor.extract(html) {
                var source = Source()
                source.draft = found.draft
                source.caption = found.description ?? ""
                source.creatorName = found.author ?? link.url.host ?? ""
                source.creatorHandle = link.url.host?.replacingOccurrences(of: "www.", with: "") ?? ""
                // Some sites leave out their own address: "/photos/soup.jpg".
                source.imageURL = found.imageURL.flatMap { URL(string: $0.absoluteString, relativeTo: link.url)?.absoluteURL }
                return source
            }
            let post = OpenGraph.post(from: html, pageURL: link.url)
            return Source.from(post)
        }
    }

    private static let browserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// No cookies or cache kept on the phone, so sites can't recognise you between recipes.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        // For the whole answer. Without it a page that keeps sending little bits never ends.
        configuration.timeoutIntervalForResource = 60
        return URLSession(configuration: configuration)
    }()

    /// Checks every hop: an allowed page can't send Umbra on to an address that isn't.
    /// Also stops an answer as soon as it's over the limit, before it fills the phone.
    private final class DownloadGuard: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let limit: Int64
        private var watch: NSKeyValueObservation?

        init(limit: Int) { self.limit = Int64(limit) }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            watch = task.observe(\.countOfBytesReceived) { [limit] task, _ in
                if task.countOfBytesReceived > limit { task.cancel() }
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            guard let next = request.url, let safe = LinkPolicy.safe(next) else {
                completionHandler(nil)
                return
            }
            var checked = request
            checked.url = safe
            completionHandler(checked)
        }
    }

    private func data(at url: URL, limit: Int = LinkPolicy.maximumPageBytes) async throws -> Data {
        guard let url = LinkPolicy.safe(url) else { throw ImportError.unreadable }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(Self.browserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        do {
            // To a file first: a huge answer fills no memory, and is dropped when it's over the limit.
            let (file, response) = try await Self.session.download(for: request, delegate: DownloadGuard(limit: limit))
            defer { try? FileManager.default.removeItem(at: file) }
            // A refused redirect ends here with its 3xx code.
            guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else { throw ImportError.unreadable }
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size <= limit else { throw ImportError.unreadable }
            return try Data(contentsOf: file)
        } catch let error as ImportError {
            throw error
        } catch {
            throw ImportError.unreadable
        }
    }

    private func text(at url: URL) async throws -> String {
        let data = try await data(at: url)
        return String(decoding: data, as: UTF8.self)
    }

    private func download(_ url: URL?) async -> Data? {
        guard let url, let data = try? await data(at: url, limit: LinkPolicy.maximumImageBytes),
              data.count > 500, LinkPolicy.isImage(data) else { return nil }
        return data
    }
}

private extension RecipeImporter.Source {
    static func from(_ post: SocialPost) -> Self {
        var source = Self()
        source.caption = post.caption
        source.creatorName = post.creatorName
        source.creatorHandle = post.username
        source.imageURL = post.imageURL
        source.avatarURL = post.avatarURL
        return source
    }
}
