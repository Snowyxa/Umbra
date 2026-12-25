import SwiftUI
import UmbraKit

/// Training → Stretching: one big button for today's routine, then the other routines and every stretch.
struct StretchingSection: View {
    let isShown: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let bend = model.bend
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                NavigationLink(value: TrainingView.Route.daily) {
                    VStack(spacing: 14) {
                        StretchMoon(reading: bend, isShown: isShown)
                        VStack(spacing: 7) {
                            Text(headline(bend))
                                .font(.umbraWide(22, .semibold))
                                .foregroundStyle(Theme.paper)
                            Text(about(bend))
                            Text(streak)
                        }
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.mist)
                        .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MoonButtonStyle())
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("\(headline(bend)). \(about(bend)). Stretched \(bend.score) percent this week.")
                .accessibilityIdentifier("dailyBend")
                .padding(.bottom, 32)

                Text("Or pick one")
                    .font(.umbraWide(17, .semibold))
                    .foregroundStyle(Theme.paper)
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 22) {
                        ForEach(StretchLibrary.browsable) { routine in
                            NavigationLink(value: TrainingView.Route.routine(routine.id)) {
                                VStack(alignment: .leading, spacing: 10) {
                                    if let first = routine.stretches.first {
                                        FigureView(first)
                                            .frame(width: 104, height: 104)
                                    }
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
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .hidesBarOnScroll()
    }

    private func headline(_ bend: BendMeter.Reading) -> String {
        bend.stretchedToday ? "Done for today" : "Today's stretch"
    }

    /// What the button is for: how long it takes, and which body part gets one stretch more.
    private func about(_ bend: BendMeter.Reading) -> String {
        bend.stretchedToday ? "Tap to do it again" : "\(model.dailyBend.lengthText), whole body, extra \(bend.stiffest.rawValue.lowercased())"
    }

    private var streak: String {
        let days = model.stretchStreak
        return days > 0 ? "\(days) \(days == 1 ? "day" : "days") in a row" : "Every stretch fills the moon"
    }
}
