import SwiftUI
import UIKit
import UmbraKit

/// The picture of an exercise or stretch: a drawing where there is a good one, or else the muscles it works.
struct FigureView: View {
    private let drawing: String?
    private let areas: [BodyArea]
    /// Also part of it, in a softer colour.
    private var lighter: [BodyArea] = []
    /// Off in lists, so the page stays calm. On, a drawing goes back and forth between its two poses.
    private var moves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ movement: Movement, moves: Bool = false) { self.init(id: movement.id, areas: movement.areas, moves: moves) }
    init(_ lift: Lift, moves: Bool = false) { self.init(id: lift.id, areas: lift.areas, moves: moves) }
    init(_ stretch: Stretch) { self.init(id: stretch.id, areas: stretch.areas, moves: false) }
    /// Everything the routine stretches, not just its first stretch.
    init(_ routine: StretchRoutine) {
        drawing = nil
        areas = routine.mainAreas
        lighter = routine.areas.filter { !routine.mainAreas.contains($0) }
    }

    private init(id: String, areas: [BodyArea], moves: Bool) {
        drawing = ExerciseArt.drawing(id)
        // The first three are what the move is for; more would light up the whole body.
        self.areas = Array(areas.prefix(3))
        self.moves = moves
    }

    var body: some View {
        Group {
            if let drawing {
                if moves, !reduceMotion, !AppModel.isUITesting {
                    TimelineView(.periodic(from: .now, by: 1.2)) { timeline in
                        pose(drawing, Int(timeline.date.timeIntervalSinceReferenceDate / 1.2) % 2 == 0 ? 1 : 2)
                    }
                } else {
                    pose(drawing, 2)
                }
            } else {
                MuscleMap(areas: areas, lighter: lighter)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func pose(_ drawing: String, _ number: Int) -> some View {
        Picture(name: "move-\(drawing)-\(number)", color: Theme.paper)
    }
}

/// The body from the front and the back. What the move is for lights up.
private struct MuscleMap: View {
    let areas: [BodyArea]
    let lighter: [BodyArea]

    var body: some View {
        HStack(spacing: 0) {
            side("front")
            side("back")
        }
    }

    private func side(_ side: String) -> some View {
        ZStack {
            Picture(name: "body-\(side)", color: Theme.mist.opacity(0.32))
            ForEach(lighter, id: \.self) { area in
                Picture(name: "body-\(side)-\(area.rawValue)", color: Theme.accent.opacity(0.4))
            }
            ForEach(areas, id: \.self) { area in
                Picture(name: "body-\(side)-\(area.rawValue)", color: Theme.accent)
            }
        }
    }
}

/// A white picture from the app, in a color of the theme. Draws nothing when there's no such picture
/// (the chest isn't on the back of the body).
private struct Picture: View {
    let name: String
    let color: Color

    var body: some View {
        if let image = UIImage(named: name) {
            Image(uiImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(color)
        }
    }
}
