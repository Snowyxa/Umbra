import SwiftUI

/// Umbra's ghost, in pixels: a hooded shadow with glowing eyes, a smirk and one fang.
/// `peek` fills a round bubble, as if it lives in there. `whole` floats on its own with a ragged hem.
///
/// The drawings come from a small script, 24 × 24 pixels. Letters are colours (see `color`), dots are empty.
struct UmbraGhost: View {
    enum Pose { case peek, whole }

    var pose: Pose = .whole
    /// 1 = eyes open, 0 = happily closed.
    var eyes: Double = 1
    /// Below 0 looks left, above 0 looks right. Pixels move one step at a time.
    var look: Double = 0
    var mouthOpen = false
    /// Goes through the hem's frames as it grows.
    var sway: Double = 0

    private typealias Pixel = (x: Int, y: Int, color: Character)

    var body: some View {
        Canvas { context, size in
            var rows = Self.frames[pose == .peek ? 0 : 1 + Int(abs(sway)) % 3].map(Array.init)
            func paint(_ pixels: [Pixel], shift: Int = 0) {
                for pixel in pixels { rows[pixel.y - (pose == .peek ? 0 : 2)][pixel.x + shift] = pixel.color }
            }
            // The floating drawing sits two rows higher.
            paint(Self.cheeks)
            paint(eyes > 0.5 ? Self.openEyes : Self.closedEyes, shift: eyes > 0.5 ? (look > 0.4 ? 1 : look < -0.4 ? -1 : 0) : 0)
            paint(mouthOpen ? Self.talking : Self.smirk)

            let side = min(size.width, size.height)
            let cell = side * (pose == .peek ? 1.08 : 1) / 24
            let left = (size.width - cell * 24) / 2
            let top = pose == .peek ? -side * 0.025 : 0
            // Neighbours with the same colour are drawn as one bar: far fewer shapes per frame.
            for (y, row) in rows.enumerated() {
                var x = 0
                while x < row.count {
                    var end = x + 1
                    while end < row.count, row[end] == row[x] { end += 1 }
                    if let color = Self.color(row[x]) {
                        // A hair of overlap, so no thin lines show between the pixels.
                        context.fill(Path(CGRect(x: left + CGFloat(x) * cell, y: top + CGFloat(y) * cell,
                                                 width: CGFloat(end - x) * cell + 0.3, height: cell + 0.3)), with: .color(color))
                    }
                    x = end
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func color(_ symbol: Character) -> Color? {
        switch symbol {
        case "O": return Color(hex: 0x05080F)
        case "D": return Color(hex: 0x1A2342)
        case "M": return Color(hex: 0x2A3866)
        case "L": return Color(hex: 0x4462A8)
        case "H": return Color(hex: 0x86AEEB)
        case "K": return Color(hex: 0x070B16)
        case "E": return Color(hex: 0xECFAFF)
        case "P": return Color(hex: 0xD87BA8)
        case "W": return Color(hex: 0xFFFFFF)
        case "B": return Theme.accent
        default: return nil
        }
    }

    private static let openEyes: [Pixel] = [(7, 9, "E"), (8, 9, "E"), (15, 9, "E"), (16, 9, "E"), (7, 10, "E"), (8, 10, "E"), (9, 10, "E"), (14, 10, "E"), (15, 10, "E"), (16, 10, "E"), (7, 11, "E"), (8, 11, "E"), (9, 11, "E"), (14, 11, "E"), (15, 11, "E"), (16, 11, "E"), (7, 12, "E"), (8, 12, "E"), (9, 12, "B"), (14, 12, "B"), (15, 12, "E"), (16, 12, "E"), (7, 13, "B"), (8, 13, "B"), (9, 13, "B"), (14, 13, "B"), (15, 13, "B"), (16, 13, "B")]
    private static let closedEyes: [Pixel] = [(7, 11, "E"), (8, 11, "E"), (15, 11, "E"), (16, 11, "E"), (6, 12, "E"), (9, 12, "E"), (14, 12, "E"), (17, 12, "E")]
    private static let cheeks: [Pixel] = [(5, 14, "P"), (6, 14, "P"), (17, 14, "P"), (18, 14, "P")]
    private static let smirk: [Pixel] = [(13, 14, "E"), (10, 15, "E"), (11, 15, "E"), (12, 15, "E"), (11, 16, "W")]
    private static let talking: [Pixel] = [(11, 14, "E"), (12, 14, "E"), (11, 15, "B"), (12, 15, "B")]

    /// The bubble drawing, then three frames of the swaying hem.
    private static let frames: [[String]] = [
        [
            "........................",
            "........................",
            "........................",
            "........................",
            "........OOOOOOO.........",
            "......OOLHHMMDDOO.......",
            ".....OLHHMMMMMDDDO......",
            "....OLHMMMMMMMMDDDO.....",
            "....OHKKKKKKKKKKKKDO....",
            "...OLKKKKKKKKKKKKKKO....",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OMMKKKKKKKKKKKKDDO...",
            "...OMMMMKKKKKKKKMDDDO...",
            "..MMLLLLLLLLMMMMMMMDDD..",
            "..DDDDDDDDDDDDDDDDDDDD..",
            ".DDDDDMDDDDDDDDDDMDDDDD.",
            "DDDDDMDDDDDDDDDDDDMDDDDD",
            "DDDDDMDDDDDDDDDDDDMDDDDD",
            "DDDDMDDDDDDDDDDDDDDMDDDD",
            "DDDDDDDDDDDDDDDDDDDDDDDD"
        ],
        [
            "........................",
            "........................",
            "........OOOOOOO.........",
            "......OOLHHMMDDOO.......",
            ".....OLHHMMMMMDDDO......",
            "....OLHMMMMMMMMDDDO.....",
            "....OHKKKKKKKKKKKKDO....",
            "...OLKKKKKKKKKKKKKKO....",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OMMKKKKKKKKKKKKDDO...",
            "...OMMMMKKKKKKKKMDDDO...",
            "...OMMMMMMMMMMMMMDDDO...",
            "..ODDDDDDDDDDDDDDDDDO...",
            "..ODDDDDDDDDDDDODDDDDO..",
            ".ODDDDDOOODDDDO.ODDDDDO.",
            "..ODDDO...ODDDO..ODDDO..",
            "...OOO.....ODO....OOO...",
            "............O...........",
            "........................",
            "........................"
        ],
        [
            "........................",
            "........................",
            "........OOOOOOO.........",
            "......OOLHHMMDDOO.......",
            ".....OLHHMMMMMDDDO......",
            "....OLHMMMMMMMMDDDO.....",
            "....OHKKKKKKKKKKKKDO....",
            "...OLKKKKKKKKKKKKKKO....",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OMMKKKKKKKKKKKKDDO...",
            "...OMMMMKKKKKKKKMDDDO...",
            "...OMMMMMMMMMMMMMDDDO...",
            "..ODDDDDDDDDDDDDDDDDO...",
            "..ODDDDDDDDDDDDODDDDDO..",
            ".OODDDDDODDDDDO.ODDDDOO.",
            "...ODDDO.ODDDO..ODDDO...",
            "....OOO...ODO....OOO....",
            "...........O............",
            "........................",
            "........................"
        ],
        [
            "........................",
            "........................",
            "........OOOOOOO.........",
            "......OOLHHMMDDOO.......",
            ".....OLHHMMMMMDDDO......",
            "....OLHMMMMMMMMDDDO.....",
            "....OHKKKKKKKKKKKKDO....",
            "...OLKKKKKKKKKKKKKKO....",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OLKKKKKKKKKKKKKKDO...",
            "...OMMKKKKKKKKKKKKDDO...",
            "...OMMMMKKKKKKKKMDDDO...",
            "...OMMMMMMMMMMMMMDDDO...",
            "..ODDDDDDDDDDDDDDDDDO...",
            "..ODDDDDDDDDDDDODDDDDO..",
            ".ODDDDDODDDDDOO.ODDDDDO.",
            "..ODDDO.ODDDO....ODDDO..",
            "...OOO...ODO......OOO...",
            "..........O.............",
            "........................",
            "........................"
        ]
    ]
}

/// The ghost at home in its bubble. It costs almost nothing: no running clock, only a blink or a glance now and then,
/// and a little hop when you change tabs.
struct GhostInBubble: View {
    let size: CGFloat
    /// Changing this makes it hop.
    var hop: String = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var eyes = 1.0
    @State private var look = 0.0
    @State private var lift: CGFloat = 0

    private var still: Bool { reduceMotion || AppModel.isUITesting }

    var body: some View {
        UmbraGhost(pose: .peek, eyes: eyes, look: look)
            .frame(width: size, height: size)
            .offset(y: lift)
            .clipShape(Circle())
            .task(id: phase) {
                guard phase == .active, !still else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(Double.random(in: 4...9)))
                    guard !Task.isCancelled else { return }
                    if Int.random(in: 0..<3) == 0 {
                        look = [-1.0, 1.0, 0].randomElement() ?? 0
                    } else {
                        eyes = 0
                        try? await Task.sleep(for: .milliseconds(150))
                        eyes = 1
                    }
                }
            }
            .onChange(of: hop) {
                guard !still else { return }
                withAnimation(.easeOut(duration: 0.12)) { lift = -size * 0.09 }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45).delay(0.12)) { lift = 0 }
            }
    }
}
