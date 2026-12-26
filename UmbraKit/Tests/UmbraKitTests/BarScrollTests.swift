import XCTest
@testable import UmbraKit

final class BarScrollTests: XCTestCase {
    private func hidden(after offsets: [Double], end: Double = 1000) -> Bool {
        var scroll = BarScroll()
        for offset in offsets { scroll.moved(to: offset, end: end) }
        return scroll.isHidden
    }

    func testARealScrollDownHidesIt() {
        XCTAssertFalse(hidden(after: [0, 10, 25]), "A small nudge doesn't")
        XCTAssertTrue(hidden(after: [0, 10, 25, 45]), "Small steps add up")
    }

    func testASmallScrollUpBringsItBack() {
        XCTAssertTrue(hidden(after: [0, 300, 290]), "A shaky finger doesn't")
        XCTAssertFalse(hidden(after: [0, 300, 290, 280]))
        XCTAssertFalse(hidden(after: [0, 300, 280, 310]), "It needs a real scroll down again")
        XCTAssertTrue(hidden(after: [0, 300, 280, 325]))
    }

    func testAnotherPageBringsItBackUntilYouScrollAgain() {
        var scroll = BarScroll()
        scroll.moved(to: 300, end: 1000)
        scroll.show()
        XCTAssertFalse(scroll.isHidden)
        scroll.moved(to: 310, end: 1000)
        XCTAssertFalse(scroll.isHidden, "Not at the first small move")
        scroll.moved(to: 345, end: 1000)
        XCTAssertTrue(scroll.isHidden)
    }

    func testTheTopAlwaysShowsIt() {
        XCTAssertFalse(hidden(after: [0, 45, 35, 0]))
        XCTAssertFalse(hidden(after: [0, 45, -60]), "Pulling down to sync")
    }

    func testBouncingIsNotScrolling() {
        XCTAssertTrue(hidden(after: [900, 1000, 1080, 1000]), "The bounce at the bottom")
        XCTAssertFalse(hidden(after: [0, 80, 0], end: 20), "A page that barely scrolls")
        XCTAssertFalse(hidden(after: [0, 80], end: -300), "A page that doesn't scroll")
    }
}
