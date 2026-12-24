import Foundation

/// The pixel moon that starts today's stretch: which square gets which colour.
///
/// Big picture: a round moon of 56 by 56 squares with craters. The light comes in from the right, like a real moon
/// that waxes. A play sign (or a tick when you're done) sits in the middle.
public enum PixelMoon {
    public static let width = 56

    public enum Shade: Hashable, Sendable {
        /// 0 is the brightest, 3 the darkest.
        case lit(Int)
        /// The part in shadow, and its slightly lighter craters and edge.
        case dark, darkEdge
        /// The sign in the middle: dark on the light part, bright on the dark part.
        case signOnLight, signOnDark
    }

    public enum Sign: Sendable { case play, tick }

    /// A small part is always lit, so there is something to fill up.
    public static func light(score: Int) -> Double { 0.12 + 0.88 * Double(min(100, max(0, score))) / 100 }

    /// Every square of the moon, grouped by colour.
    /// - Parameter light: 0 is dark, 1 is a full moon.
    public static func squares(light: Double, sign: Sign) -> [Shade: [(x: Int, y: Int)]] {
        var found: [Shade: [(x: Int, y: Int)]] = [:]
        for y in 0..<width {
            for x in 0..<width {
                guard let shade = shade(x: x, y: y, light: light, sign: sign) else { continue }
                found[shade, default: []].append((x, y))
            }
        }
        return found
    }

    /// nil outside the moon.
    static func shade(x: Int, y: Int, light: Double, sign: Sign) -> Shade? {
        let radius = Double(width) / 2
        let u = (Double(x) + 0.5 - radius) / radius, v = (Double(y) + 0.5 - radius) / radius
        let distance = (u * u + v * v).squareRoot()
        guard distance <= 1 else { return nil }

        // Mixing two colours in a chessboard-like pattern, as in old games.
        let mix = (Double(pattern[y % 4][x % 4]) + 0.5) / 16 - 0.5
        // How deep in a crater: above 0 inside, below 0 on its bright rim.
        var depth = 0.0
        for crater in craters {
            let du = u - crater.x, dv = v - crater.y
            let away = (du * du + dv * dv).squareRoot()
            if away < crater.size {
                depth = du + dv < crater.size * 0.35 ? 1 : 0.35
            } else if away < crater.size + 2.2 / Double(width), du + dv > 0 {
                depth = -0.6
            }
        }

        // Everything right of this curve is lit.
        let border = max(0, 1 - v * v).squareRoot() * (1 - 2 * light)
        let isLit = light > 0 && (light >= 1 || u > border + mix * 0.12)
        if isSign(sign, x: x, y: y) { return isLit ? .signOnLight : .signOnDark }
        guard isLit else { return depth > 0 || distance > 1 - 2.4 / Double(width) ? .darkEdge : .dark }
        let level = 0.35 + 1.5 * max(0, distance - 0.45) + 0.3 * (v - u) + 1.1 * depth + 0.8 * mix
        return .lit(max(0, min(3, Int(level))))
    }

    private static func isSign(_ sign: Sign, x: Int, y: Int) -> Bool {
        switch sign {
        case .play:
            let column = x - 23
            return (0..<13).contains(column) && abs(Double(y) + 0.5 - 28) < 8.5 - Double(column) * 0.65
        case .tick:
            let row = y - 22, column = x - 20
            return tick.indices.contains(row) && tick[row].indices.contains(column) && tick[row][column] == "#"
        }
    }

    private static let pattern = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

    private static let craters: [(x: Double, y: Double, size: Double)] = [
        (-0.38, -0.3, 0.2), (0.28, -0.48, 0.13), (0.36, 0.2, 0.24), (-0.2, 0.38, 0.15),
        (-0.62, 0.22, 0.1), (0.02, -0.02, 0.09), (0.62, -0.2, 0.09), (0.1, 0.7, 0.1)
    ]

    private static let tick: [[Character]] = [
        "..............##",
        "............####",
        "...........####.",
        "..........####..",
        ".........####...",
        "##......####....",
        "####...####.....",
        ".####.####......",
        "..#######.......",
        "...#####........",
        "....###.........",
        ".....#.........."
    ].map(Array.init)
}
