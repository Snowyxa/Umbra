import Foundation

/// Which web addresses Umbra may open for a shared link.
///
/// A link comes from outside (a post, a page, another app), so it's not trusted: only normal, encrypted
/// addresses on the public internet. Never your router, another device at home, or a file on the phone.
public enum LinkPolicy {
    /// Pages and photos bigger than this aren't recipes.
    public static let maximumPageBytes = 12_000_000
    public static let maximumImageBytes = 20_000_000

    /// The address to use, with http upgraded to https. Nil when it isn't allowed.
    public static func safe(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              parts.user == nil, parts.password == nil,
              let host = parts.host?.lowercased(), isPublic(host),
              parts.port == nil || parts.port == 443 || parts.port == 80 else { return nil }
        parts.scheme = "https"
        parts.port = nil
        return parts.url
    }

    /// A normal name like "www.instagram.com". Bare IP addresses are never a recipe page, so none are allowed.
    static func isPublic(_ host: String) -> Bool {
        let name = host.hasSuffix(".") ? String(host.dropLast()) : host
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty }), !name.contains(":"), !name.contains("["),
              let last = labels.last, last.contains(where: \.isLetter), !last.hasPrefix("0x") else { return false }
        let local: Set<Substring> = ["local", "localhost", "internal", "lan", "home", "arpa", "intranet", "corp", "private", "test", "invalid", "onion"]
        return !local.contains(last)
    }

    /// The first bytes of a JPEG, PNG, GIF, WebP or HEIC/AVIF picture.
    public static func isImage(_ data: Data) -> Bool {
        let head = [UInt8](data.prefix(12))
        guard head.count == 12 else { return false }
        if head.starts(with: [0xFF, 0xD8, 0xFF]) || head.starts(with: [0x89, 0x50, 0x4E, 0x47]) || head.starts(with: Array("GIF8".utf8)) { return true }
        if head.starts(with: Array("RIFF".utf8)), Array(head[8..<12]) == Array("WEBP".utf8) { return true }
        return Array(head[4..<8]) == Array("ftyp".utf8)
    }
}
