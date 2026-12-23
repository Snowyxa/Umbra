import SwiftUI
import UmbraKit

/// Training → Stretching: one big button for today's routine, then the other routines and every stretch.
struct StretchingSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let bend = model.bend
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NavigationLink(value: TrainingView.Route.daily) {
                    VStack(spacing: 34) {
                        StretchMoon(reading: bend, length: model.dailyBend.lengthText)
                        VStack(spacing: 6) {
                            Text(headline(bend))
                                .font(.umbraWide(18, .semibold))
                                .foregroundStyle(Theme.paper)
                            Text(streak)
                                .font(.umbraWide(14, .medium))
                                .foregroundStyle(Theme.mist)
                        }
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(bend.stretchedToday ? "Stretched today" : "Start today's stretch"), \(model.dailyBend.lengthText). \(headline(bend)). Stretched \(bend.score) percent this week.")
                .accessibilityIdentifier("dailyBend")
                .padding(.top, 12)
                .padding(.bottom, 32)

                Text("Or pick one")
                    .font(.umbraWide(17, .semibold))
                    .foregroundStyle(Theme.paper)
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

    private func headline(_ bend: BendMeter.Reading) -> String {
        bend.stretchedToday ? "Nice, that's today done" : "Your \(bend.stiffest.rawValue.lowercased()) need\(bend.stiffest == .back ? "s" : "") it most"
    }

    private var streak: String {
        let days = model.stretchStreak
        return days > 0 ? "\(days) \(days == 1 ? "day" : "days") in a row" : "Every stretch lets in more light"
    }
}
