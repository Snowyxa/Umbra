import SwiftUI
import UmbraKit

/// Settings row of themes. Each tile is a tiny Umbra in that theme's own colours: three rings and a line.
/// Tapping one changes the whole app straight away. The list lives in `AppTheme`.
struct ThemePicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(AppTheme.allCases) { theme in
                    let isSelected = theme == model.settings.theme
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) { model.settings.theme = theme }
                    } label: {
                        VStack(spacing: 10) {
                            ThemeTile(palette: theme.palette)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                                        .stroke(isSelected ? Theme.accent : .clear, lineWidth: 2)
                                        .padding(-4)
                                )
                            Text(theme.title)
                                .font(.umbraWide(11, .semibold))
                                .foregroundStyle(isSelected ? Theme.paper : Theme.mist)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(theme.title)
                    .accessibilityHint(theme.detail)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("theme-\(theme.id)")
                }
            }
            Text(model.settings.theme.detail)
                .font(.footnote)
                .foregroundStyle(Theme.mist)
        }
        .padding(.vertical, 12)
    }
}

private struct ThemeTile: View {
    let palette: ThemePalette

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ring(palette.moon)
                ring(palette.jade)
                ring(palette.indigo)
            }
            Capsule().fill(Color(hex: palette.accent)).frame(width: 30, height: 4)
            Capsule().fill(Color(hex: palette.mist).opacity(0.6)).frame(width: 20, height: 3)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 74)
        .background(Color(hex: palette.ink), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        // A thin edge, so a tile in the page's own colour still shows.
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.mist.opacity(0.3), lineWidth: 0.5))
    }

    private func ring(_ hex: UInt32) -> some View {
        Circle().stroke(Color(hex: hex), lineWidth: 2.5).frame(width: 11, height: 11)
    }
}
