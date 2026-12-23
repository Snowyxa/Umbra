import SwiftUI
import UmbraKit

/// Training → Stretching: the Bend-O-Meter, today's routine, all routines, and every stretch.
struct StretchingSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let bend = model.bend
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                BendMeterView(reading: bend, streak: model.stretchStreak)
                    .padding(.vertical, 8)
                NavigationLink(value: TrainingView.Route.daily) {
                    TrainingRow(symbol: "figure.flexibility", title: bend.stretchedToday ? "Stretched today" : "Daily bend",
                                detail: "\(model.dailyBend.subtitle) · \(model.dailyBend.lengthText)", done: bend.stretchedToday)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dailyBend")

                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(StretchLibrary.browsable) { routine in
                            NavigationLink(value: TrainingView.Route.routine(routine.id)) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Image(systemName: routine.symbol)
                                        .font(.system(size: 24, weight: .light))
                                        .foregroundStyle(Theme.paper.opacity(0.85))
                                        .frame(height: 30)
                                    Text(routine.title)
                                        .font(.umbraWide(13, .semibold))
                                        .foregroundStyle(Theme.paper)
                                        .lineLimit(2)
                                    Text(routine.lengthText)
                                        .font(.umbraWide(11, .medium))
                                        .foregroundStyle(Theme.mist)
                                }
                                .frame(width: 104, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("routine-\(routine.id)")
                        }
                    }
                }
                .scrollIndicators(.hidden)

                RowDivider()
                NavigationLink(value: TrainingView.Route.stretches) {
                    TrainingRow(symbol: "books.vertical", title: "All stretches", detail: "\(StretchLibrary.all.count) stretches with how-to and cautions", done: false)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
    }
}
