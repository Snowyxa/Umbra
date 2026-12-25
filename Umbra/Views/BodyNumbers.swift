import SwiftUI
import UmbraKit

/// On the Body page: height, what your scale says you're made of, and what Umbra works out from it.
/// Folded away, because you rarely change it. Your weight itself changes with "Log weight".
struct BodyNumbers: View {
    @Environment(AppModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            rows.padding(.top, 8)
        } label: {
            Text("HEIGHT, FAT AND MUSCLE").umbraLabelStyle()
                .accessibilityIdentifier("bodyNumbers")
        }
        .tint(Theme.mist)
    }

    private var rows: some View {
        @Bindable var model = model
        let height = Binding<Int>(
            get: { Int(model.profile.heightCm.rounded()) },
            set: { model.profile.heightCm = Double($0) }
        )
        return VStack(alignment: .leading, spacing: 0) {
            WheelRow(title: "Height", selection: height, options: Array(140...220)) { "\($0) cm" }
            RowDivider()
            WheelRow(title: "Body fat", selection: part(\.fatPercent), options: tenths(BodyComposition.fatRange), label: percent)
            RowDivider()
            WheelRow(title: "Muscle", selection: part(\.musclePercent), options: tenths(BodyComposition.muscleRange), label: percent)
            RowDivider()
            WheelRow(title: "Bone", selection: part(\.bonePercent), options: tenths(BodyComposition.boneRange), label: percent)
            if let body = model.profile.bodyComposition, !body.isEmpty {
                CompositionBar(weightKg: model.profile.weightKg, composition: body)
                    .padding(.vertical, 12)
            }
            RowDivider()
            fact("Resting burn", "\(Int(model.restingBurn.kcal)) kcal a day")
                .accessibilityIdentifier("restingBurn")
            RowDivider()
            fact("Max heart rate", "\(Int(model.profile.maxHeartRate(on: Date(), calendar: model.calendar))) bpm")
            Text(note)
                .font(.footnote)
                .foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        ProfileRow(title: title) {
            Text(value).font(.umbraWide(15, .medium)).foregroundStyle(Theme.mist)
        }
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        guard let body = model.profile.bodyComposition, body.fatPercent != nil else {
            return "Add your body fat % from the gym scale for more precise calories: muscle burns more than fat, so two people with the same weight can burn very differently."
        }
        return body.isValid
            ? "Calories use your fat-free mass (Cunningham), so your muscle counts. Scales aren't perfect, but the same scale shows your trend well."
            : "Those numbers add up to more than 100%. Check them: calories use your weight for now."
    }

    private func part(_ key: WritableKeyPath<BodyComposition, Double?>) -> Binding<Double?> {
        Binding(
            get: { (model.profile.bodyComposition?[keyPath: key] ?? nil).map { ($0 * 10).rounded() / 10 } },
            set: { value in
                var body = model.profile.bodyComposition ?? BodyComposition()
                body[keyPath: key] = value
                model.profile.bodyComposition = body.isEmpty ? nil : body
            }
        )
    }

    private func tenths(_ range: ClosedRange<Double>) -> [Double?] {
        [nil] + Array(stride(from: Int(range.lowerBound * 10), through: Int(range.upperBound * 10), by: 1)).map { Double($0) / 10 }
    }

    private func percent(_ value: Double?) -> String {
        value.map { String(format: "%.1f %%", $0) } ?? "Not set"
    }
}

/// What the body is made of, as one bar: fat, muscle, bone and the rest (organs, water).
private struct CompositionBar: View {
    let weightKg: Double
    let composition: BodyComposition

    var body: some View {
        let parts: [(String, Double?, Color)] = [
            ("Muscle", composition.musclePercent, Theme.accent),
            ("Fat", composition.fatPercent, Theme.paper.opacity(0.75)),
            ("Bone", composition.bonePercent, Theme.mist)
        ]
        let known = parts.compactMap { part in part.1.map { (part.0, $0, part.2) } }
        let rest = max(0, 100 - known.reduce(0) { $0 + $1.1 })
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(known, id: \.0) { part in
                        Capsule().fill(part.2).frame(width: max(2, geometry.size.width * part.1 / 100 - 2))
                    }
                    Capsule().fill(Theme.hairline)
                }
            }
            .frame(height: 8)
            HStack(spacing: 14) {
                ForEach(known, id: \.0) { part in
                    legend(part.0, part.1, part.2)
                }
                legend("Other", rest, Theme.hairline)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legend(_ name: String, _ percent: Double, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(name) \(String(format: "%.1f", weightKg * percent / 100)) kg")
                .font(.umbraWide(11, .semibold))
                .foregroundStyle(Theme.mist)
        }
    }
}
