import SwiftUI
import UIKit
import UmbraKit

/// Settings row of app icons to pick from. Tapping one swaps the Home Screen icon
/// (iOS shows its own short "icon changed" alert). The list lives in `AppIconCatalog`.
struct AppIconPicker: View {
    static let storageKey = "appIconID"
    /// What iOS says the icon is right now.
    static var currentID: String { AppIconCatalog.option(forAlternateName: UIApplication.shared.alternateIconName).id }

    @State private var current = AppIconCatalog.option(forAlternateName: UIApplication.shared.alternateIconName)
    @AppStorage(AppIconPicker.storageKey) private var storedID = AppIconPicker.currentID
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(AppIconCatalog.all) { option in
                        Button { choose(option) } label: { tile(option) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.title)
                            .accessibilityAddTraits(option == current ? .isSelected : [])
                            .accessibilityIdentifier("appIcon-\(option.id)")
                    }
                }
                // Room for the selection ring (it sits 4 pt outside each tile), so the first
                // tile's ring isn't cut off by the scroll view's edge.
                .padding(.vertical, 6)
                .padding(.horizontal, 6)
            }
            .scrollClipDisabled()
            Text(failed ? "Couldn't change the icon. Try again." : current.title)
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .padding(.vertical, 8)
        .onAppear { storedID = current.id }
    }

    private func tile(_ option: AppIconOption) -> some View {
        Image(option.previewAsset)
            .resizable()
            .scaledToFill()
            .frame(width: 62, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(option == current ? Theme.accent : .clear, lineWidth: 2)
                    .padding(-4)
            )
    }

    private func choose(_ option: AppIconOption) {
        guard option != current, UIApplication.shared.supportsAlternateIcons else { return }
        UIApplication.shared.setAlternateIconName(option.alternateName) { error in
            DispatchQueue.main.async {
                failed = error != nil
                if error == nil { withAnimation(.snappy) { current = option; storedID = option.id } }
            }
        }
    }
}
