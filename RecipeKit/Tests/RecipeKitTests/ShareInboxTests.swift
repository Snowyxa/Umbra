import XCTest
@testable import RecipeKit

final class ShareInboxTests: XCTestCase {
    private var inbox: ShareInbox!

    override func setUp() {
        inbox = ShareInbox(folder: FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)"))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: inbox.folder)
    }

    func testAddListAndRemove() throws {
        XCTAssertTrue(inbox.items().isEmpty)
        try inbox.add("https://www.instagram.com/reel/AAA/", now: Date(timeIntervalSince1970: 100))
        try inbox.add("Look! https://youtu.be/BBB", now: Date(timeIntervalSince1970: 200))
        XCTAssertEqual(inbox.items().map(\.source), ["YouTube", "Instagram"], "Newest first")
        inbox.remove(try XCTUnwrap(inbox.items().first).id)
        XCTAssertEqual(inbox.items().map(\.source), ["Instagram"])
    }

    func testSameLinkIsKeptOnceAndStartsFresh() throws {
        try inbox.add("https://www.instagram.com/reel/AAA/?igsh=one")
        var item = try XCTUnwrap(inbox.items().first)
        item.attempts = 3
        item.problem = "No connection"
        try inbox.save(item)
        XCTAssertFalse(try XCTUnwrap(inbox.items().first).isWaiting)
        try inbox.add("https://www.instagram.com/reel/AAA/?igsh=two")
        XCTAssertEqual(inbox.items().count, 1)
        XCTAssertTrue(try XCTUnwrap(inbox.items().first).isWaiting)
    }

    func testALongTextKeepsOnlyItsLink() throws {
        try inbox.add(String(repeating: "word ", count: 2000) + "https://youtu.be/BBB")
        XCTAssertEqual(inbox.items().map(\.text), ["https://youtu.be/BBB"])
    }

    func testLossyListSkipsOnlyTheBrokenEntry() throws {
        let data = Data(#"[{"id":"00000000-0000-0000-0000-000000000001","name":"Drinks","createdAt":0},{"name":5},{"id":"00000000-0000-0000-0000-000000000002","name":"Soup","createdAt":0}]"#.utf8)
        let list = try JSONDecoder().decode(LossyList<RecipeFolder>.self, from: data)
        XCTAssertEqual(list.elements.map(\.name), ["Drinks", "Soup"])
        XCTAssertEqual(list.skipped, 1)
    }
}
