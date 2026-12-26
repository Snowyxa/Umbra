/// Decides when the bar at the bottom slides away: after a real scroll down, and it's back after a small scroll up.
public struct BarScroll: Sendable {
    public private(set) var isHidden = false
    /// Where the page was when it last turned around.
    private var turn = 0.0
    private var last = 0.0

    static let downToHide = 40.0
    static let upToShow = 16.0

    public init() {}

    /// The bar is back for another reason than scrolling: you went to another page. Hiding it takes a new scroll down.
    public mutating func show() {
        isHidden = false
        turn = last
    }

    /// - Parameters:
    ///   - offset: how far the page is scrolled down.
    ///   - end: how far it can scroll.
    public mutating func moved(to offset: Double, end: Double) {
        // The bounce at the top and the bottom isn't scrolling.
        let now = min(max(offset, 0), max(end, 0))
        if isHidden ? now > last : now < last { turn = now }
        last = now
        if now <= 0 {
            isHidden = false
        } else if isHidden {
            if turn - now >= Self.upToShow { isHidden = false; turn = now }
        } else if now - turn >= Self.downToHide {
            isHidden = true
            turn = now
        }
    }
}
