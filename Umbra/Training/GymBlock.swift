import SwiftUI
import UmbraKit

/// The guided gym workouts as pictures: tap one and you're in it. The last tile holds every exercise.
struct GymBlock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Gym")
                .font(.umbraWide(17, .semibold))
                .foregroundStyle(Theme.paper)
            if let trend = model.hrvTrend {
                HRVTrendLine(trend: trend)
            } else if let calibration = model.summary(for: model.today)?.calibration(Calibration.hrvTrendNights), !calibration.isDone {
                Text("HRV trend is calibrating: \(calibration.text)")
                    .font(.umbraWide(13, .medium))
                    .foregroundStyle(Theme.mist)
            }
            let tiles = self.tiles
            VStack(spacing: 12) {
                ForEach(Array(stride(from: 0, to: tiles.count, by: 2)), id: \.self) { row in
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(tiles[row..<min(row + 2, tiles.count)]) { tile in
                            NavigationLink(value: tile.route) {
                                GymTile(cover: tile.cover, title: tile.title, detail: tile.detail)
                            }
                            .accessibilityIdentifier(tile.id)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private struct Tile: Identifiable {
        let id: String
        let route: TrainingView.Route
        let cover: Movement?
        let title, detail: String
    }

    private var tiles: [Tile] {
        TrainingLibrary.workouts.map { workout in
            Tile(id: "workout-\(workout.id)", route: .workout(workout.id), cover: workout.cover, title: workout.title,
                 detail: "\(SessionBuilder.minutes(model.session(for: workout))) min")
        } + [Tile(id: "exerciseLibrary", route: .exercises, cover: TrainingLibrary.movement("pull-up"), title: "All exercises",
                  detail: "\(TrainingLibrary.movements.count) moves")]
    }
}

private struct GymTile: View {
    let cover: Movement?
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let cover {
                FigureView(cover)
                    .frame(maxWidth: .infinity)
                    .frame(height: 112)
                    .padding(.bottom, 8)
            }
            Text(title)
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Theme.paper)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
            Text(detail)
                .font(.umbraWide(12, .medium))
                .foregroundStyle(Theme.mist)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// What you set once: your usual week and how Umbra builds your sessions.
struct PlanBlock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your plan")
                .font(.umbraWide(17, .semibold))
                .foregroundStyle(Theme.paper)
                .padding(.bottom, 6)
            NavigationLink(value: TrainingView.Route.week) {
                TrainingRow(symbol: "calendar", title: "Usual week",
                            detail: model.weekPlan.isEmpty ? "Optional: Umbra then plans each day around it" : tomorrow, done: false)
            }
            .accessibilityIdentifier("usualWeek")
            RowDivider()
            NavigationLink(value: TrainingView.Route.setup) {
                TrainingRow(symbol: "slider.horizontal.3", title: "Made for you", detail: "Gym time, focus, mobile joints and your steps", done: false)
            }
            .accessibilityIdentifier("trainingSetup")
            if model.settings.shoeGuideEnabled {
                RowDivider()
                NavigationLink(value: TrainingView.Route.shoes) {
                    TrainingRow(symbol: "shoe", title: "Shoes", detail: "What to look for with your feet", done: false)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var tomorrow: String {
        let sessions = model.weekPlan.sessions(on: model.todayWeekday % 7 + 1)
        return "Tomorrow: " + (sessions.isEmpty ? "nothing planned" : sessions.map(\.title).joined(separator: " + "))
    }
}

/// One quiet line: how this week's HRV compares with your normal.
struct HRVTrendLine: View {
    let trend: HRVReadiness.Trend

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: trend == .above ? "arrow.up.right" : trend == .below ? "arrow.down.right" : "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(trend == .below ? Theme.amber : Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.title)
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.paper)
                Text(trend.advice)
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hrvTrend")
    }
}
