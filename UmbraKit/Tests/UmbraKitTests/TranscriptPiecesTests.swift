import XCTest
@testable import UmbraKit

final class TranscriptPiecesTests: XCTestCase {
    func testWordsBeforeAPauseAreKept() {
        var pieces = TranscriptPieces()
        pieces.hear("I slept", complete: false)
        pieces.hear("I slept badly.", complete: true)
        pieces.hear("Can I", complete: false)
        pieces.hear("Can I still train?", complete: true)
        XCTAssertEqual(pieces.text, "I slept badly. Can I still train?")
    }

    func testRepeatedOrEmptyResultsChangeNothing() {
        var pieces = TranscriptPieces()
        pieces.hear("Hello", complete: true)
        pieces.hear("Hello", complete: true)
        pieces.hear("Hello", complete: false)
        pieces.hear("", complete: true)
        XCTAssertEqual(pieces.text, "Hello")
    }

    func testAResultWithEverythingDoesNotDouble() {
        var pieces = TranscriptPieces()
        pieces.hear("One.", complete: true)
        pieces.hear("One. Two.", complete: true)
        XCTAssertEqual(pieces.text, "One. Two.")
    }
}
