import SwiftUI
import UmbraKit

/// Add or edit an activity, like WHOOP's "Add activity": pick what you did, when it started and ended, save.
/// Editing a detected activity turns it into your own entry; the detection stays hidden.
struct ActivityEditorView: View {
    enum Target: Identifiable {
        case new(DayKey)
        case existing(ActivitySummary)

        var id: String {
            switch self {
            case .new(let day): return "new-\(day)"
            case .existing(let activity): return activity.id
            }
        }
    }

    let target: Target
    /// Closes the editor from the screen that opened it. `dismiss()` called from inside the delete
    /// confirmation only closes the confirmation on recent iOS, which left the editor stuck open.
    var close: (() -> Void)? = nil
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kind: ActivitySummary.Kind = .activity
    @State private var start = Date()
    @State private var end = Date()
    @State private var pickingKind = false
    @State private var confirmDelete = false
    @State private var loaded = false
    /// Worked out once: it reads a month of days.
    @State private var review: LookBack.Review?

    private var original: ActivitySummary? {
        if case .existing(let activity) = target { return activity }
        return nil
    }

    private var isValid: Bool { end.timeIntervalSince(start) >= 60 && end <= Date().addingTimeInterval(600) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(original == nil ? "ADD ACTIVITY" : "EDIT ACTIVITY")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { finish() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("closeEditor")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let original, original.wasAutoDetected {
                        HStack(spacing: 12) {
                            Image(systemName: "waveform.path.ecg")
                                .foregroundStyle(Theme.accent)
                            Text("Umbra found this from your heart rate. Fix what's wrong and it becomes your own entry.")
                                .font(.umbraWide(13, .medium))
                                .foregroundStyle(Theme.paper)
                        }
                        .padding(16)
                        .background(Theme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(.top, 24)
                    }

                    Button { pickingKind = true } label: {
                        HStack(spacing: 16) {
                            Image(systemName: ActivityLook.icon(kind))
                                .font(.system(size: 22))
                                .foregroundStyle(ActivityLook.color(kind))
                                .frame(width: 32)
                            Text(kind == .activity && original == nil ? "SELECT ACTIVITY" : kind.title.uppercased())
                                .font(.umbraWide(15))
                                .tracking(1.4)
                                .foregroundStyle(Theme.paper)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(Theme.mist)
                        }
                        .padding(.horizontal, 20)
                        .frame(height: 70)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 24)
                    .accessibilityIdentifier("selectActivity")

                    SectionTitle(text: "TIME").padding(.top, 36)
                    TimeRow(title: "Start time", date: $start)
                        .accessibilityIdentifier("startTime")
                    TimeRow(title: "End time", date: $end)
                        .accessibilityIdentifier("endTime")
                    if !isValid {
                        Text(end <= start ? "The end has to be after the start." : "The end can't be in the future.")
                            .font(.footnote)
                            .foregroundStyle(Theme.crimson)
                            .padding(.top, 8)
                    }

                    if let original, original.averageHeartRate > 0 {
                        SectionTitle(text: "RECORDED").padding(.top, 36)
                        StatLine(title: "Average heart rate", value: "\(original.averageHeartRate) bpm")
                        StatLine(title: "Highest heart rate", value: "\(original.maxHeartRate) bpm")
                        if !original.kind.isRest {
                            StatLine(title: "Strain", value: Format.oneDecimal(original.strain))
                            StatLine(title: "Active calories", value: "\(Int(original.calories)) kcal")
                        }
                        if let review {
                            SectionTitle(text: "WHAT IT DID").padding(.top, 36)
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(review.lines, id: \.self) { line in
                                    Text(line).foregroundStyle(Theme.paper)
                                }
                                Text(review.tip).foregroundStyle(Theme.accent)
                            }
                            .font(.umbraWide(14, .medium))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 10)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("workoutReview")
                        }
                    }

                    if original != nil {
                        Button { confirmDelete = true } label: {
                            Text("DELETE ACTIVITY")
                                .font(.umbraWide(13))
                                .tracking(1.4)
                                .foregroundStyle(Theme.crimson)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                        }
                        .padding(.top, 32)
                        .accessibilityIdentifier("deleteActivity")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            Button(action: save) {
                Text("SAVE")
                    .font(.umbraWide(15))
                    .tracking(1.8)
                    .foregroundStyle(isValid ? Theme.ink : Theme.mist)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .background(isValid ? Theme.paper : Theme.card, in: Capsule())
            }
            .disabled(!isValid)
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .accessibilityIdentifier("saveActivity")
        }
        .background(Theme.ink.ignoresSafeArea())
        .onAppear(perform: load)
        .sheet(isPresented: $pickingKind) {
            KindPicker(selection: $kind)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
        }
        .confirmationDialog("Delete this activity?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let original { model.removeActivity(original) }
                // Let the confirmation finish closing first, then close the editor.
                DispatchQueue.main.async { finish() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        switch target {
        case .existing(let activity):
            kind = activity.kind
            start = activity.start
            end = activity.end
            review = model.review(of: activity)
        case .new(let day):
            // Default: the last hour today (from midnight at the latest), or 18:00–19:00 on an earlier day.
            let now = Date()
            if day == model.today {
                let rounded = (now.timeIntervalSinceReferenceDate / 300).rounded(.down) * 300
                end = Date(timeIntervalSinceReferenceDate: rounded)
            } else {
                end = day.startDate(in: model.calendar).addingTimeInterval(19 * 3600)
            }
            // Never before midnight, so an activity added from Today stays on Today.
            start = max(end.addingTimeInterval(-3600), day.startDate(in: model.calendar))
        }
    }

    private func save() {
        if let original {
            model.updateActivity(original, kind: kind, start: start, end: end)
        } else {
            model.addActivity(kind: kind, start: start, end: end)
        }
        finish()
    }

    private func finish() {
        if let close { close() } else { dismiss() }
    }
}

private struct SectionTitle: View {
    let text: String
    var body: some View {
        HStack(spacing: 12) {
            Text(text)
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
            Rectangle().fill(Theme.hairline).frame(height: 1)
        }
        .padding(.bottom, 8)
    }
}

private struct TimeRow: View {
    let title: String
    @Binding var date: Date

    var body: some View {
        HStack {
            Text(title)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer()
            DatePicker(title, selection: $date, in: ...Date().addingTimeInterval(600))
                .labelsHidden()
                .colorScheme(Theme.colorScheme)
        }
        .padding(.vertical, 10)
    }
}

private struct StatLine: View {
    let title: String
    let value: String
    var body: some View {
        HStack {
            Text(title).font(.umbraWide(14, .medium)).foregroundStyle(Theme.mist)
            Spacer()
            Text(value).font(.umbraNumber(16)).foregroundStyle(Theme.paper)
        }
        .padding(.vertical, 8)
    }
}

/// A grid of activity kinds.
private struct KindPicker: View {
    @Binding var selection: ActivitySummary.Kind
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("What did you do?")
                    .font(.umbraWide(18, .semibold))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 28)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                    ForEach(ActivitySummary.Kind.pickable, id: \.self) { kind in
                        Button {
                            selection = kind
                            dismiss()
                        } label: {
                            VStack(spacing: 8) {
                                Image(systemName: ActivityLook.icon(kind))
                                    .font(.system(size: 22))
                                    .foregroundStyle(ActivityLook.color(kind))
                                Text(kind.title)
                                    .font(.umbraWide(12, .semibold))
                                    .foregroundStyle(Theme.paper)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 84)
                            .background(selection == kind ? Theme.accent.opacity(0.22) : Theme.cardRaised,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selection == kind ? Theme.accent : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("kind-\(kind.rawValue)")
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }
}
