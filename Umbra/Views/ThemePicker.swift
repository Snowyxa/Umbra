import SwiftUI
import UmbraKit

/// Settings grid of themes: Umbra's own, the ones you made, and a plus to make another.
/// Each tile is a tiny Umbra in that theme's colours. Tapping one changes the whole app straight away.
struct ThemePicker: View {
    @Environment(AppModel.self) private var model
    @State private var editing: CustomTheme?

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 5)

    var body: some View {
        let look = model.settings.look
        VStack(alignment: .leading, spacing: 14) {
            LazyVGrid(columns: columns, alignment: .center, spacing: 18) {
                ForEach(AppTheme.allCases) { theme in
                    tile(ThemeLook(theme), isSelected: look.id == theme.id) { model.settings.choose(theme) }
                }
                ForEach(model.settings.customThemes) { mine in
                    tile(ThemeLook(mine), isSelected: look.id == mine.id) { model.settings.save(mine) }
                }
                newTile
            }
            HStack {
                Text(look.builtIn?.detail ?? "Made by you.")
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
                Spacer(minLength: 12)
                if let mine = model.settings.customThemes.first(where: { $0.id == look.id }) {
                    Button("Edit") { editing = mine }
                        .font(.umbraWide(14, .semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("editTheme")
                }
            }
            .frame(minHeight: 24)
        }
        .padding(.vertical, 12)
        .sheet(item: $editing) { mine in
            ThemeMaker(draft: mine)
                .presentationDetents([.large])
                .presentationBackground(Theme.ink)
                .presentationCornerRadius(28)
        }
    }

    private func tile(_ look: ThemeLook, isSelected: Bool, choose: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeInOut(duration: 0.3), choose) } label: {
            VStack(spacing: 10) {
                ThemeTile(palette: look.palette)
                    .overlay(
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .stroke(isSelected ? Theme.accent : .clear, lineWidth: 2)
                            .padding(-4)
                    )
                tileName(look.title, isSelected: isSelected)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(look.title)
        .accessibilityHint(look.builtIn?.detail ?? "Made by you.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("theme-\(look.id)")
    }

    private var newTile: some View {
        Button { editing = CustomTheme(from: model.settings.look.palette) } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity)
                    .frame(height: ThemeTile.height)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.mist.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                tileName("Your own", isSelected: false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Make your own theme")
        .accessibilityIdentifier("theme-new")
    }

    private func tileName(_ name: String, isSelected: Bool) -> some View {
        Text(name)
            .font(.umbraWide(11, .semibold))
            .foregroundStyle(isSelected ? Theme.paper : Theme.mist)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct ThemeTile: View {
    static let height: CGFloat = 74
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
        .frame(height: Self.height)
        .background(Color(hex: palette.ink), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        // A thin edge, so a tile in the page's own colour still shows.
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.mist.opacity(0.3), lineWidth: 0.5))
    }

    private func ring(_ hex: UInt32) -> some View {
        Circle().stroke(Color(hex: hex), lineWidth: 2.5).frame(width: 11, height: 11)
    }
}

/// Make or change your own theme: four colours and a name, with a live example on top.
/// The app itself only changes when you save.
private struct ThemeMaker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: CustomTheme
    @State private var confirmDelete = false

    private var isSaved: Bool { model.settings.customThemes.contains { $0.id == draft.id } }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("YOUR THEME")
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
                    .accessibilityIdentifier("closeThemeMaker")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ThemeExample(palette: draft.palette)
                        .padding(.vertical, 20)
                    ProfileRow(title: "Name") {
                        TextField("My theme", text: $draft.name)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(Theme.mist)
                            .font(.umbraWide(15, .medium))
                            .submitLabel(.done)
                            .accessibilityIdentifier("themeName")
                    }
                    RowDivider()
                    colorRow("Background", \.background)
                    RowDivider()
                    colorRow("Accent", \.accent)
                    RowDivider()
                    colorRow("Sleep", \.sleep)
                    RowDivider()
                    colorRow("Strain", \.strain)
                    Text("Umbra matches the rest. A colour that would be hard to read is made a little lighter or darker, as you see in the example. Recovery stays green, yellow and red.")
                        .font(.footnote)
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 10)

                    if isSaved {
                        Button("Delete theme") { confirmDelete = true }
                            .font(.umbraWide(15, .semibold))
                            .foregroundStyle(Theme.crimson)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 32)
                            .accessibilityIdentifier("deleteTheme")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)

            Button {
                withAnimation(.easeInOut(duration: 0.3)) { model.settings.save(draft) }
                dismiss()
            } label: {
                Text("SAVE")
                    .font(.umbraWide(14)).tracking(1.4)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .accessibilityIdentifier("saveTheme")
        }
        .confirmationDialog("Delete this theme?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                model.settings.deleteTheme(id: draft.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func colorRow(_ title: String, _ key: WritableKeyPath<CustomTheme, UInt32>) -> some View {
        let color = Binding<Color>(
            get: { Color(hex: draft[keyPath: key]) },
            set: { draft[keyPath: key] = $0.hex }
        )
        return ColorPicker(selection: color, supportsOpacity: false) {
            Text(title)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
        }
        .padding(.vertical, 12)
        .accessibilityIdentifier("color-\(title)")
    }
}

/// A small piece of Home in the colours you're choosing.
private struct ThemeExample: View {
    let palette: ThemePalette

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 0) {
                ring("SLEEP", "82%", palette.moon, 0.82)
                ring("RECOVERY", "74%", palette.jade, 0.74)
                ring("STRAIN", "11.2", palette.indigo, 0.53)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Last night").font(.umbraWide(15, .semibold)).foregroundStyle(Color(hex: palette.paper))
                Text("7 h 41 asleep").font(.footnote).foregroundStyle(Color(hex: palette.mist))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: palette.card), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("Button")
                .font(.umbraWide(14, .semibold))
                .foregroundStyle(Color(hex: palette.ink))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(Color(hex: palette.accent), in: Capsule())
        }
        .padding(20)
        .background(Color(hex: palette.ink), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.mist.opacity(0.3), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example of your theme")
    }

    private func ring(_ title: String, _ value: String, _ hex: UInt32, _ fraction: Double) -> some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color(hex: palette.hairline), lineWidth: 6)
                Circle().trim(from: 0, to: fraction)
                    .stroke(Color(hex: hex), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(value).font(.umbraNumber(18)).foregroundStyle(Color(hex: palette.paper))
            }
            .frame(width: 68, height: 68)
            Text(title).font(.umbraLabel).tracking(1.2).foregroundStyle(Color(hex: palette.mist))
        }
        .frame(maxWidth: .infinity)
    }
}
