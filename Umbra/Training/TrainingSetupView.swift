import SwiftUI
import UmbraKit

/// How you train: time, focus, joints that are too mobile, and your step on each ladder.
struct TrainingSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            BackBar(title: "MADE FOR YOU") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    section("GYM TIME", "Warm-up included. Umbra leaves out the extras first when time is short.") {
                        Chips(items: TrainingProfile.minuteChoices, isOn: { $0 == model.care.profile.sessionMinutes }, title: { "\($0) min" }) {
                            model.care.profile.sessionMinutes = $0
                        }
                    }
                    section("ALWAYS INCLUDE", model.care.profile.focus.contains(.lowerAbs)
                            ? "Lower abs: feel your pelvis curl up, not just your legs lift. A layer of fat there goes when your whole body gets leaner; no exercise can pick the spot."
                            : "Added to every gym session, also a short one.") {
                        Chips(items: TrainingProfile.Focus.allCases.filter { $0 != .calisthenics }, isOn: { model.care.profile.focus.contains($0) }, title: \.title) {
                            model.care.profile.focus.formSymmetricDifference([$0])
                        }
                    }
                    section("VERY MOBILE JOINTS", "Joints that bend further than other people's need strength, not more stretching. Umbra skips stretches there and keeps your wrists straight.") {
                        Chips(items: [BodyArea.wrists, .shoulders, .ankles, .lowerBack, .hips], isOn: { model.care.profile.hypermobile.contains($0) }, title: \.title) {
                            model.care.profile.hypermobile.formSymmetricDifference([$0])
                        }
                    }
                    section("YOUR STEPS", "Start easy. Two easy sessions in a row move you up by themselves.") {
                        VStack(spacing: 0) {
                            ForEach(TrainingLibrary.ladders) { ladder in
                                LadderRow(ladder: ladder)
                                RowDivider()
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private func section<Content: View>(_ title: String, _ text: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            TrainingTitle(title)
            content()
            Text(text).font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One ladder: tap to choose the step that fits you.
private struct LadderRow: View {
    let ladder: Ladder
    @Environment(AppModel.self) private var model

    var body: some View {
        let step = model.care.progress.step(of: ladder)
        Menu {
            ForEach(Array(ladder.steps.enumerated()), id: \.offset) { index, id in
                Button { withAnimation(.snappy) { model.care.progress.setStep(index, of: ladder) } } label: {
                    if index == step { Label(name(id), systemImage: "checkmark") } else { Text(name(id)) }
                }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(ladder.title).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                    Text(name(ladder.steps[step])).font(.umbraWide(13, .medium)).foregroundStyle(Theme.mist)
                }
                Spacer()
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(0..<ladder.steps.count, id: \.self) { index in
                        Capsule().fill(index <= step ? Theme.accent : Theme.hairline).frame(width: 6, height: 8 + CGFloat(index) * 6)
                    }
                }
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
    }

    private func name(_ id: String) -> String { TrainingLibrary.movement(id)?.name ?? id }
}

/// A row of choices that wraps to the next line.
struct Chips<Item: Hashable>: View {
    let items: [Item]
    let isOn: (Item) -> Bool
    let title: (Item) -> String
    let tap: (Item) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                let on = isOn(item)
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.2)) { tap(item) }
                } label: {
                    Text(title(item))
                        .font(.umbraWide(13, .semibold))
                        .foregroundStyle(on ? Theme.ink : Theme.paper)
                        .padding(.horizontal, 15)
                        .frame(height: 38)
                        .background(on ? Theme.accent : Theme.card, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("chip-\(title(item))")
            }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: places(subviews, width: width).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, point) in places(subviews, width: bounds.width).points.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func places(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += row + spacing
                row = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            row = max(row, size.height)
        }
        return (points, y + row)
    }
}

/// What to look for in a shoe. Stands on its own, so it's easy to take out later (see `ShoeGuide`).
struct ShoeGuideView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            BackBar(title: "SHOES") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    question("WHAT FOR?") {
                        Chips(items: ShoeGuide.Use.allCases, isOn: { $0 == model.care.shoes.use }, title: \.rawValue) { model.care.shoes.use = $0 }
                    }
                    question("YOUR FOOT") {
                        Chips(items: ShoeGuide.Arch.allCases, isOn: { $0 == model.care.shoes.arch }, title: \.rawValue) { model.care.shoes.arch = $0 }
                        Text(ShoeGuide.test).font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
                    }
                    Toggle(isOn: $model.care.shoes.sore) {
                        Text("Sore feet, shins or knees after a day on them").font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper)
                    }
                    .tint(Theme.accent)
                    question("LOOK FOR") {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(ShoeGuide.lookFor(model.care.shoes), id: \.self) { tip in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
                                    Text(tip).font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    Text(ShoeGuide.proof).font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 120)
                .animation(.snappy, value: model.care.shoes)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private func question<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            TrainingTitle(title)
            content()
        }
    }
}
