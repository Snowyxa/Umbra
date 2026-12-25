import SwiftUI

// The pieces most pages share: the title bar, a full page, rows and the sheets behind them.

/// The title in the middle, with a blue X or back arrow on the left.
struct PageHeader: View {
    let title: String
    var symbol = "xmark"
    var size: CGFloat = 20
    let id: String
    let close: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(.umbraWide(14))
                .tracking(1.6)
                .foregroundStyle(Theme.paper)
            HStack {
                Button(action: close) {
                    Image(systemName: symbol)
                        .font(.system(size: size, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(symbol == "xmark" ? "Close" : "Back")
                .accessibilityIdentifier(id)
                Spacer()
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }
}

/// Full page with a blue X, a centred title and a scrolling body.
struct DetailPage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let closeID: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: title, size: 18, id: closeID) { dismiss() }

            ScrollView {
                content()
                    .padding(.horizontal, 24)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

/// A small heading with its rows underneath. No boxes.
struct ProfileSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
                .padding(.bottom, 4)
            content()
        }
    }
}

/// The small arrow that says "this opens something".
struct Chevron: View {
    var size: CGFloat = 12

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Theme.mist)
    }
}

/// The blue icon at the end of a row that does something.
struct RowIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Theme.accent)
    }
}

struct ProfileRow<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer(minLength: 16)
            trailing()
        }
        .padding(.vertical, 16)
    }
}

/// A word you tap on and off.
struct Chip: View {
    let title: String
    let isOn: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.umbraWide(13, .semibold))
                .foregroundStyle(isOn ? Theme.ink : Theme.paper)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(isOn ? Theme.accent : Theme.cardRaised, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

/// A row with a switch.
struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    let id: String

    var body: some View {
        ProfileRow(title: title) {
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(Theme.accent)
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
        }
    }
}

/// A row with a menu to pick from.
struct MenuRow<Items: View>: View {
    let title: String
    let value: String
    let id: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        ProfileRow(title: title) {
            Menu {
                items()
            } label: {
                HStack(spacing: 4) {
                    Text(value)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11))
                }
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.accent)
            }
            .accessibilityIdentifier(id)
        }
    }
}

extension View {
    /// The small grey explanation under a setting.
    func settingNote() -> some View {
        font(.footnote)
            .foregroundStyle(Theme.mist)
            .padding(.bottom, 6)
    }
}

/// A row that slides up a small wheel picker when tapped.
struct WheelRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    /// Just before the wheel opens: where to put it when nothing is chosen yet.
    var onOpen: () -> Void = {}
    @State private var isPicking = false

    var body: some View {
        Button {
            onOpen()
            isPicking = true
        } label: {
            HStack {
                Text(title)
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer(minLength: 16)
                Text(label(selection))
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.mist)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.mist.opacity(0.6))
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("row-\(title)")
        .sheet(isPresented: $isPicking) {
            WheelPickerSheet(title: title, selection: $selection, options: options, label: label)
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }
}

/// The small sheet with the scrolling number wheel.
private struct WheelPickerSheet<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(label(option))
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.paper)
                        .tag(option)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .padding(.horizontal, 24)
        }
        .accessibilityIdentifier("wheelSheet")
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
    }
}

// MARK: - Sharing a file

struct SharedFile: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// iOS's share sheet (AirDrop, Files, Mail, Messages…).
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension View {
    /// Opens the share sheet as soon as there's a file.
    func shareSheet(_ file: Binding<SharedFile?>) -> some View {
        sheet(item: file) { ShareSheet(url: $0.url).presentationDetents([.medium, .large]) }
    }
}
