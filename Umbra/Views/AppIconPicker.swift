import SwiftUI
import UIKit
import UmbraKit

/// The icon on your Home Screen. iOS remembers which one it is; this asks iOS and changes it.
@MainActor
@Observable
final class AppIconStore {
    static let shared = AppIconStore()
    private(set) var current = AppIconCatalog.option(forAlternateName: UIApplication.shared.alternateIconName)
    @ObservationIgnored private var following: Task<Void, Never>?

    /// False when iOS refused. iOS shows its own short "icon changed" message.
    @discardableResult
    func set(_ option: AppIconOption) async -> Bool {
        guard option != current else { return true }
        guard UIApplication.shared.supportsAlternateIcons else { return false }
        do {
            try await UIApplication.shared.setAlternateIconName(option.alternateName)
            current = option
            return true
        } catch {
            return false
        }
    }

    /// You picked a theme: its icon comes along. Waits a moment, so trying a few themes gives one message, not five.
    func follow(_ theme: AppTheme) {
        following?.cancel()
        following = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            await set(AppIconCatalog.option(for: theme, current: current))
        }
    }

    /// You picked an icon yourself: that one wins from a theme you tapped just before.
    func stopFollowing() { following?.cancel() }
}

/// Settings row of app icons to pick from, the ones that go with your theme first. The list lives in `AppIconCatalog`.
struct AppIconPicker: View {
    @Environment(AppModel.self) private var model
    @State private var failed = false

    private var current: AppIconOption { AppIconStore.shared.current }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(AppIconCatalog.sorted(for: model.settings.look.builtIn)) { option in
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
        .animation(.snappy, value: current)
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
        AppIconStore.shared.stopFollowing()
        Task { failed = await !AppIconStore.shared.set(option) }
    }
}
