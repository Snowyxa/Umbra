import SwiftUI
import UmbraKit

/// Profile → What Umbra learned: what has become yours, and what it still needs.
struct LearnedView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PageHeader(title: "WHAT UMBRA LEARNED", symbol: "chevron.left", size: 18, id: "closeLearned") { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ForEach(model.learned.items) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.title.uppercased()).umbraLabelStyle()
                            Text(item.value)
                                .font(.umbraNumber(24))
                                .foregroundStyle(Theme.paper)
                            Text(item.note)
                                .font(.umbraWide(13, .medium))
                                .foregroundStyle(Theme.mist)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }

                    RowDivider()
                    ToggleRow(title: "Morning check-in", isOn: $model.settings.checkInEnabled, id: "checkInToggle")
                    ToggleRow(title: "Menstrual cycle", isOn: $model.settings.cycleEnabled, id: "cycleToggle")
                    Text("Shows a card in Health with your cycle day and phase. Off hides it; your dates stay.").settingNote()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}
