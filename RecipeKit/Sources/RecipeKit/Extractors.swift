import Foundation

/// What we could read from a social post or a page: the text, who made it and the picture.
public struct SocialPost: Equatable, Hashable, Sendable {
    public var caption: String
    /// Handle without "@".
    public var username: String
    /// Display name; falls back to the username.
    public var creatorName: String
    public var imageURL: URL?
    public var avatarURL: URL?
    /// A title, when the page has one apart from the caption (YouTube, websites).
    public var title: String?

    public init(caption: String, username: String, creatorName: String? = nil, imageURL: URL? = nil,
                avatarURL: URL? = nil, title: String? = nil) {
        self.caption = caption
        self.username = username
        let name = creatorName?.trimmingCharacters(in: .whitespaces) ?? ""
        self.creatorName = name.isEmpty ? username : name
        self.imageURL = imageURL
        self.avatarURL = avatarURL
        self.title = title
    }

    /// True when nothing useful was found.
    public var isEmpty: Bool { caption.isEmpty && imageURL == nil && (title ?? "").isEmpty }
}

/// Reads Instagram's public embed page (`/p/{code}/embed/captioned/`).
public enum InstagramEmbedExtractor {
    public static func extract(_ html: String) -> SocialPost {
        let username = HTMLText.firstMatch(#"class="[^"]*UsernameText[^"]*"[^>]*>([^<]+)<"#, in: html)
            ?? HTMLText.firstMatch(#"class="[^"]*Username[^"]*"[^>]*>(?:<[^>]+>)*([^<]+)<"#, in: html)
            ?? HTMLText.firstMatch(#""username":"([^"]+)""#, in: html)
            ?? ""
        let cleanName = HTMLText.decodeEntities(username).trimmingCharacters(in: .whitespacesAndNewlines)

        // The caption sits in <div class="Caption">, starting with a link to the username.
        var caption = ""
        if let block = HTMLText.firstMatch(#"<div class="Caption"[^>]*>([\s\S]*?)<div class="CaptionComments""#, in: html)
            ?? HTMLText.firstMatch(#"<div class="Caption"[^>]*>([\s\S]*?)</div>"#, in: html) {
            // Drop the username link at the start.
            let withoutName = HTMLText.replace(block, #"^\s*<a[^>]*class="[^"]*CaptionUsername[^"]*"[^>]*>[\s\S]*?</a>"#, "")
            caption = HTMLText.plainText(withoutName)
        } else if let json = HTMLText.jsonString(after: "caption", in: html) {
            caption = json
        }
        if !cleanName.isEmpty, caption.hasPrefix(cleanName) {
            caption = String(caption.dropFirst(cleanName.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let image = HTMLText.firstMatch(#"class="[^"]*EmbeddedMediaImage[^"]*"[^>]*src="([^"]+)""#, in: html)
            ?? HTMLText.firstMatch(#"<img[^>]*src="([^"]+)"[^>]*class="[^"]*EmbeddedMediaImage"#, in: html)
            ?? HTMLText.meta("og:image", in: html)
        let avatar = HTMLText.firstMatch(#"class="[^"]*(?:Avatar|ProfilePic)[^"]*"[\s\S]{0,300}?<img[^>]*src="([^"]+)""#, in: html)
            ?? HTMLText.firstMatch(#"<img[^>]*src="([^"]+)"[^>]*alt="[^"]*profile picture"#, in: html)

        return SocialPost(caption: caption, username: cleanName, creatorName: nil,
                          imageURL: url(image), avatarURL: url(avatar))
    }

    static func url(_ raw: String?) -> URL? {
        guard let raw else { return nil }
        return URL(string: HTMLText.decodeEntities(raw))
    }
}

/// TikTok's oEmbed answer.
public struct TikTokOEmbed: Decodable, Equatable, Sendable {
    public var title: String?
    public var author_name: String?
    public var author_unique_id: String?
    public var author_url: String?
    public var thumbnail_url: String?

    /// The post from an oEmbed JSON answer, or nil if it doesn't decode.
    public static func post(from data: Data) -> SocialPost? {
        guard let embed = try? JSONDecoder().decode(TikTokOEmbed.self, from: data) else { return nil }
        var handle = embed.author_unique_id ?? ""
        if handle.isEmpty, let author = embed.author_url, let last = URL(string: author)?.lastPathComponent {
            handle = last
        }
        handle = handle.hasPrefix("@") ? String(handle.dropFirst()) : handle
        return SocialPost(caption: embed.title ?? "", username: handle, creatorName: embed.author_name,
                          imageURL: embed.thumbnail_url.flatMap { URL(string: $0) }, avatarURL: nil)
    }
}

/// Reads a YouTube watch page: title, the full description and the channel.
public enum YouTubeExtractor {
    public static func extract(_ html: String, videoID: String?) -> SocialPost {
        let title = HTMLText.meta("og:title", in: html)
            ?? HTMLText.jsonString(after: "title", in: html)
            ?? ""
        let description = HTMLText.jsonString(after: "shortDescription", in: html)
            ?? HTMLText.meta("og:description", in: html)
            ?? ""
        let channel = HTMLText.jsonString(after: "ownerChannelName", in: html)
            ?? HTMLText.jsonString(after: "author", in: html)
            ?? HTMLText.firstMatch(#"<link itemprop="name" content="([^"]+)""#, in: html)
            ?? ""
        var handle = HTMLText.firstMatch(#""canonicalBaseUrl":"/@([^"]+)""#, in: html) ?? ""
        if handle.isEmpty { handle = channel.replacingOccurrences(of: " ", with: "").lowercased() }
        var image = HTMLText.meta("og:image", in: html).flatMap { URL(string: $0) }
        if let videoID { image = URL(string: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg") }
        return SocialPost(caption: description, username: handle, creatorName: channel, imageURL: image,
                          avatarURL: nil, title: title.isEmpty ? nil : HTMLText.decodeEntities(title))
    }
}

/// The plain Open Graph tags any page has: title, picture, description, site.
public enum OpenGraph {
    public static func post(from html: String, pageURL: URL) -> SocialPost {
        let title = HTMLText.meta("og:title", in: html)
            ?? HTMLText.firstMatch(#"<title[^>]*>([^<]+)</title>"#, in: html).map(HTMLText.decodeEntities)
        let description = HTMLText.meta("og:description", in: html) ?? HTMLText.meta("description", in: html) ?? ""
        let site = HTMLText.meta("og:site_name", in: html) ?? pageURL.host?.replacingOccurrences(of: "www.", with: "") ?? ""
        var image: URL?
        if let raw = HTMLText.meta("og:image", in: html) ?? HTMLText.meta("twitter:image", in: html) {
            image = URL(string: raw, relativeTo: pageURL)?.absoluteURL
        }
        let author = HTMLText.meta("author", in: html)
        let handle = (pageURL.host ?? site).replacingOccurrences(of: "www.", with: "")
        return SocialPost(caption: description, username: handle, creatorName: author ?? site, imageURL: image,
                          avatarURL: nil, title: title?.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
