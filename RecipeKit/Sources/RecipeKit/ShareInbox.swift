import Foundation

/// Links shared to Umbra that still have to become recipes.
///
/// The Share sheet only drops the link here (instant), so it can close right away. The app turns it
/// into a recipe. Every link is its own small file, so the two never get in each other's way, and a
/// link that fails stays visible instead of getting lost.
public struct ShareInbox: Sendable {
    public struct Item: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID
        /// What the other app shared: a link, or text with a link in it.
        public var text: String
        public var addedAt: Date
        public var attempts: Int
        /// Why the last try failed, in plain words.
        public var problem: String?

        public init(id: UUID = UUID(), text: String, addedAt: Date = Date(), attempts: Int = 0, problem: String? = nil) {
            self.id = id
            self.text = text
            self.addedAt = addedAt
            self.attempts = attempts
            self.problem = problem
        }

        /// Tried by itself this many times; after that only when you tap Try again.
        public static let automaticAttempts = 3

        public var isWaiting: Bool { attempts < Self.automaticAttempts }

        /// "Instagram", or the text itself when there's no link in it.
        public var source: String { LinkResolver.resolve(text)?.platform.title ?? "Shared text" }
    }

    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// Saves a shared link. The same link waiting twice is kept once.
    public func add(_ text: String, now: Date = Date()) throws {
        var clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // A whole article shared as text: only its link matters.
        if clean.count > 4000 { clean = LinkResolver.firstURL(in: clean)?.absoluteString ?? String(clean.prefix(4000)) }
        let link = LinkResolver.resolve(clean)?.url
        if let same = items().first(where: { $0.text == clean || (link != nil && LinkResolver.resolve($0.text)?.url == link) }) {
            // Shared again: give it a fresh start.
            try save(Item(id: same.id, text: clean, addedAt: now))
            return
        }
        try save(Item(text: clean, addedAt: now))
    }

    public func save(_ item: Item) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(item).write(to: file(item.id), options: .atomic)
    }

    /// Everything that's waiting, newest first.
    public func items() -> [Item] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Item.self, from: Data(contentsOf: $0)) }
            .sorted { $0.addedAt > $1.addedAt }
    }

    public func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(id))
    }

    private func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }
}

/// A list that skips entries it can't read instead of failing as a whole, so one odd recipe
/// never hides (or wipes) all the others.
public struct LossyList<Element: Decodable>: Decodable {
    public var elements: [Element] = []
    /// How many entries couldn't be read.
    public var skipped = 0

    private struct Anything: Decodable { init(from decoder: Decoder) throws {} }

    public init(from decoder: Decoder) throws {
        var list = try decoder.unkeyedContainer()
        while !list.isAtEnd {
            if let element = try? list.decode(Element.self) {
                elements.append(element)
            } else {
                _ = try list.decode(Anything.self)
                skipped += 1
            }
        }
    }
}
