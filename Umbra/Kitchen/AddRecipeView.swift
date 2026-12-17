import SwiftUI
import RecipeKit

/// Full page for pasting a link. The Share sheet does the same thing from other apps.
struct AddRecipeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var link = ""
    @FocusState private var focused: Bool
    let opened: (Recipe) -> Void

    var body: some View {
        let kitchen = model.kitchen

        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Text("ADD RECIPE")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closeAddRecipe")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            VStack(alignment: .leading, spacing: 18) {
                Text("Paste a link to a post or recipe page.")
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.mist)

                HStack(spacing: 10) {
                    TextField("", text: $link, prompt: Text("instagram.com/reel/…").foregroundStyle(Theme.mist))
                        .font(.umbraWide(15, .medium))
                        .foregroundStyle(Theme.paper)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit(save)
                        .accessibilityIdentifier("recipeLink")
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { link = first }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .tint(Theme.accent)
                }
                .padding(.leading, 16)
                .padding(.trailing, 6)
                .frame(height: 52)
                .background(Theme.card, in: Capsule())

                Text("Works with Instagram, TikTok, YouTube, Facebook and most recipe websites.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)

                if let error = kitchen.importError {
                    Text(error)
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.paper)
                        .accessibilityIdentifier("importError")
                }

                Spacer()

                Button(action: save) {
                    ZStack {
                        if kitchen.importing {
                            ProgressView().tint(Theme.paper)
                        } else {
                            Text("SAVE RECIPE")
                                .font(.umbraWide(14))
                                .tracking(1.4)
                        }
                    }
                    .foregroundStyle(Theme.paper)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(link.isEmpty ? Theme.card : Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(link.isEmpty || kitchen.importing)
                .accessibilityIdentifier("saveRecipe")
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 16)
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear { focused = true }
    }

    private func save() {
        guard !link.isEmpty else { return }
        Task {
            if let recipe = await model.kitchen.importLink(link) {
                opened(recipe)
            }
        }
    }
}
