import Foundation

/// A link someone shared, sorted by where it points.
public struct SharedLink: Equatable, Hashable, Sendable {
    public var platform: RecipePlatform
    /// The cleaned link, without tracking bits like "?igsh=".
    public var url: URL
    /// The post code or video id, when the platform has one.
    public var id: String?

    public init(platform: RecipePlatform, url: URL, id: String? = nil) {
        self.platform = platform
        self.url = url
        self.id = id
    }

    /// For Instagram: the public embed page, which carries the caption, photo and username.
    public var embedURL: URL? {
        guard platform == .instagram, let id else { return nil }
        return URL(string: "https://www.instagram.com/p/\(id)/embed/captioned/")
    }

    /// For TikTok: the oEmbed address that returns the caption, author and thumbnail as JSON.
    public var oEmbedURL: URL? {
        guard platform == .tiktok else { return nil }
        var components = URLComponents(string: "https://www.tiktok.com/oembed")
        components?.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
        return components?.url
    }

    /// For YouTube: the video's thumbnail.
    public var thumbnailURL: URL? {
        guard platform == .youtube, let id else { return nil }
        return URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")
    }
}

/// Finds the link in shared text and works out what it is.
public enum LinkResolver {
    /// The first web link in the text, sorted by platform. Nil when there is no link.
    public static func resolve(_ text: String) -> SharedLink? {
        guard let url = firstURL(in: text), let host = url.host?.lowercased() else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)
        /// The site itself or a part of it ("m.youtube.com"), never a lookalike ("notyoutube.com").
        func isOn(_ sites: String...) -> Bool { sites.contains { host == $0 || host.hasSuffix("." + $0) } }

        if isOn("instagram.com", "instagr.am") {
            if let index = parts.firstIndex(where: { ["p", "reel", "reels", "tv"].contains($0) }), index + 1 < parts.count,
               isPostCode(parts[index + 1]),
               let post = URL(string: "https://www.instagram.com/\(parts[index] == "reels" ? "reel" : parts[index])/\(parts[index + 1])/") {
                return SharedLink(platform: .instagram, url: post, id: parts[index + 1])
            }
            return SharedLink(platform: .instagram, url: stripped(url))
        }
        if isOn("tiktok.com") {
            let id = parts.firstIndex(of: "video").flatMap { $0 + 1 < parts.count ? parts[$0 + 1] : nil }
            return SharedLink(platform: .tiktok, url: stripped(url), id: id)
        }
        if isOn("youtu.be") {
            return youtube(parts.first)
        }
        if isOn("youtube.com") {
            if let index = parts.firstIndex(where: { ["shorts", "embed", "live"].contains($0) }), index + 1 < parts.count {
                return youtube(parts[index + 1])
            }
            let v = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value
            return youtube(v) ?? SharedLink(platform: .youtube, url: url)
        }
        if isOn("facebook.com", "fb.watch", "fb.com") {
            return SharedLink(platform: .facebook, url: url)
        }
        return SharedLink(platform: .web, url: url)
    }

    static func youtube(_ id: String?) -> SharedLink? {
        guard let id, isPostCode(id), let url = URL(string: "https://www.youtube.com/watch?v=\(id)") else { return nil }
        return SharedLink(platform: .youtube, url: url, id: id)
    }

    /// Post and video codes only hold letters, digits, "-" and "_". Anything else isn't put into an address.
    static func isPostCode(_ code: String) -> Bool {
        !code.isEmpty && code.count <= 64 && code.utf8.allSatisfy {
            (0x30...0x39).contains($0) || (0x41...0x5A).contains($0) || (0x61...0x7A).contains($0) || $0 == 0x2D || $0 == 0x5F
        }
    }

    /// Drops the query (share tracking) but keeps the path.
    static func stripped(_ url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = nil
        components?.fragment = nil
        return components?.url ?? url
    }

    /// The first http(s) link in some text.
    public static func firstURL(in text: String) -> URL? {
        guard let match = HTMLText.firstMatch(#"(https?://[^\s<>"'”]+)"#, in: text, group: 1) else {
            // A bare "instagram.com/reel/..." without the scheme.
            if let bare = HTMLText.firstMatch(#"\b((?:www\.)?(?:instagram|tiktok|youtube|facebook)\.com/[^\s<>"']+|youtu\.be/[^\s<>"']+)"#, in: text, group: 1) {
                return URL(string: "https://" + bare)
            }
            return nil
        }
        let trimmed = match.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]}"))
        return URL(string: trimmed)
    }
}
