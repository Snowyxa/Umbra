import SwiftUI
import UmbraKit

/// The first thing a new person sees: who the numbers are about, and how to get the band ready.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var setup = ProfileSetup()

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 32) {
                    VStack(spacing: 12) {
                        Image(uiImage: Theme.logoMark())
                            .resizable()
                            .scaledToFit()
                            .frame(width: 76, height: 76)
                            .accessibilityHidden(true)
                        Text("About you")
                            .font(.umbraWide(24))
                            .foregroundStyle(Theme.paper)
                        Text("So your numbers are really yours.")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.mist)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 32)

                    rows

                    ProfileSection(title: "NEXT: YOUR BAND") {
                        Text("Close the WHOOP app.\nKeep your band close to your phone.")
                            .font(.umbraWide(14, .medium))
                            .foregroundStyle(Theme.paper)
                            .lineSpacing(4)
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            startButton
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ProfileRow(title: "Name") {
                TextField("Optional", text: $setup.name)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Theme.mist)
                    .font(.umbraWide(15, .medium))
                    .submitLabel(.done)
                    .accessibilityIdentifier("setupName")
            }
            RowDivider()
            WheelRow(title: "Born in", selection: $setup.birthYear, options: ProfileSetup.birthYears.map(Optional.init),
                     label: { $0.map { String($0) } ?? "Choose" },
                     onOpen: { setup.birthYear = setup.birthYear ?? ProfileSetup.suggestedBirthYear })
            RowDivider()
            WheelRow(title: "Sex", selection: $setup.sex, options: Sex.allCases.map(Optional.init),
                     label: { $0.map { $0 == .male ? "Male" : "Female" } ?? "Choose" },
                     onOpen: { setup.sex = setup.sex ?? ProfileSetup.suggestedSex })
            RowDivider()
            WheelRow(title: "Height", selection: $setup.heightCm, options: ProfileSetup.heightsCm.map(Optional.init),
                     label: { $0.map { "\($0) cm" } ?? "Choose" },
                     onOpen: { setup.heightCm = setup.heightCm ?? ProfileSetup.suggestedHeightCm })
            RowDivider()
            WheelRow(title: "Weight", selection: $setup.weightKg, options: ProfileSetup.weightsKg.map(Optional.init),
                     label: { $0.map { "\($0) kg" } ?? "Choose" },
                     onOpen: { setup.weightKg = setup.weightKg ?? ProfileSetup.suggestedWeightKg })
        }
    }

    private var startButton: some View {
        Button {
            if let profile = setup.profile { model.finishSetup(profile) }
        } label: {
            Text("Start")
                .font(.umbraWide(16))
                .foregroundStyle(setup.isComplete ? Theme.ink : Theme.mist)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(setup.isComplete ? Theme.accent : Theme.cardRaised, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!setup.isComplete)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .accessibilityIdentifier("setupStart")
    }
}
