import SwiftUI
import WidgetKit

/// Recovery, sleep and strain on the lock screen and the home screen.
@main
struct UmbraWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Umbra", provider: Provider()) { NumbersView(entry: $0) }
            .configurationDisplayName("Umbra")
            .description("Your recovery, sleep and strain.")
            .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall])
    }
}

struct NumbersEntry: TimelineEntry {
    let date: Date
    /// nil = nothing for today yet.
    let numbers: WidgetNumbers?
}

struct Provider: TimelineProvider {
    private static let example = WidgetNumbers(recovery: 72, zone: 2, sleep: 88, strain: 9.4, until: .distantFuture)

    func placeholder(in context: Context) -> NumbersEntry { NumbersEntry(date: .now, numbers: Self.example) }

    func getSnapshot(in context: Context, completion: @escaping (NumbersEntry) -> Void) {
        completion(NumbersEntry(date: .now, numbers: context.isPreview ? Self.example : current(at: .now)))
    }

    /// The app asks for a new one when a number changes, so iOS never has to wake this up for nothing.
    func getTimeline(in context: Context, completion: @escaping (Timeline<NumbersEntry>) -> Void) {
        var entries = [NumbersEntry(date: .now, numbers: current(at: .now))]
        if let until = entries[0].numbers?.until { entries.append(NumbersEntry(date: until, numbers: nil)) }
        completion(Timeline(entries: entries, policy: .never))
    }

    private func current(at now: Date) -> WidgetNumbers? { WidgetNumbers.load().flatMap { $0.until > now ? $0 : nil } }
}

struct NumbersView: View {
    let entry: NumbersEntry
    @Environment(\.widgetFamily) private var family

    private var numbers: WidgetNumbers? { entry.numbers }
    private var recovery: String { numbers?.recovery.map { "\($0)%" } ?? "—" }
    private var sleep: String { numbers?.sleep.map { "\($0)%" } ?? "—" }
    private var strain: String { numbers?.strain.map { String(format: "%.1f", $0) } ?? "—" }

    var body: some View {
        content
            .containerBackground(for: .widget) { Color(red: 0.043, green: 0.071, blue: 0.094) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(numbers == nil ? "Umbra: open the app for today" : "Recovery \(recovery), sleep \(sleep), strain \(strain)")
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(numbers?.recovery ?? 0), in: 0...100) { Text("REC") } currentValueLabel: { Text(numbers?.recovery.map(String.init) ?? "—") }
                .gaugeStyle(.accessoryCircular)
        case .accessoryInline:
            Text("Recovery \(recovery) · Strain \(strain)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                line("Recovery", recovery)
                line("Sleep", sleep)
                line("Strain", strain)
            }
        default:
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(recovery).font(.system(size: 38, weight: .semibold, design: .rounded)).foregroundStyle(color)
                    Text("Recovery").font(.caption).foregroundStyle(.white.opacity(0.65))
                }
                Spacer(minLength: 0)
                line("Sleep", sleep)
                line("Strain", strain)
            }
            .foregroundStyle(.white)
        }
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer(minLength: 4)
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.footnote)
    }

    private var color: Color {
        switch numbers?.zone {
        case 0: return Color(red: 0.95, green: 0.32, blue: 0.38)
        case 1: return Color(red: 0.98, green: 0.78, blue: 0.30)
        case 2: return Color(red: 0.36, green: 0.86, blue: 0.55)
        default: return .white
        }
    }
}
