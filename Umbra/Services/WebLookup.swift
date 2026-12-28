import Foundation

/// Lets the Coach look something up online: a short summary from Wikipedia.
/// Free, no account. Only the search words are sent, never your health data.
enum WebLookup {
    static func summary(for query: String) async -> String? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var search = URLComponents(string: "https://en.wikipedia.org/w/rest.php/v1/search/page") else { return nil }
        search.queryItems = [URLQueryItem(name: "q", value: String(trimmed.prefix(120))), URLQueryItem(name: "limit", value: "1")]
        guard let searchURL = search.url,
              let found: SearchResult = await fetch(searchURL),
              let key = found.pages.first?.key,
              let encoded = key.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let summaryURL = URL(string: "https://en.wikipedia.org/api/rest_v1/page/summary/" + encoded),
              let summary: Summary = await fetch(summaryURL) else { return nil }
        let text = summary.extract.trimmingCharacters(in: .whitespacesAndNewlines)
        // A list of everything a word can mean answers nothing.
        guard !text.isEmpty, summary.type != "disambiguation" else { return nil }
        return "\(summary.title) (Wikipedia): " + String(text.prefix(900))
    }

    private struct SearchResult: Decodable {
        struct Page: Decodable { let key: String }
        let pages: [Page]
    }

    private struct Summary: Decodable {
        let title: String
        let extract: String
        let type: String?
    }

    private static func fetch<T: Decodable>(_ url: URL) async -> T? {
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Umbra/1.0 (personal iPhone app)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
