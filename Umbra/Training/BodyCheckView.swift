import SwiftUI
import UmbraKit

/// The guided check: danger signs, then one small test per page, then what your answers fit best.
struct BodyCheckView: View {
    let check: BodyCheck
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var page = Page.danger
    @State private var answers: [String: Int] = [:]
    @State private var pain: Int?

    private enum Page: Equatable { case danger, stop, test(Int), result }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: back) {
                    Image(systemName: page == .danger || page == .stop || page == .result ? "xmark" : "chevron.left")
                        .font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.accent).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("closeCheck")
                GeometryReader { geometry in
                    Capsule().fill(Theme.hairline)
                        .overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: geometry.size.width * progress) }
                }
                .frame(height: 4)
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 12)

            ScrollView {
                Group {
                    switch page {
                    case .danger: danger
                    case .stop: stop
                    case .test(let index): test(check.tests[index], index)
                    case .result: result
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                .id(pageID)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private var pageID: String {
        if case .test(let index) = page { return "test\(index)" }
        return "\(page)"
    }

    private var progress: Double {
        switch page {
        case .danger, .stop: return 0.04
        case .test(let index): return Double(index + 1) / Double(check.tests.count + 1)
        case .result: return 1
        }
    }

    private func go(_ next: Page) { withAnimation(.snappy(duration: 0.3)) { page = next } }

    private func back() {
        if case .test(let index) = page { go(index == 0 ? .danger : .test(index - 1)) } else { dismiss() }
    }

    private var danger: some View {
        VStack(alignment: .leading, spacing: 22) {
            title("\(check.area.title) check", "First, is any of this true?")
            VStack(spacing: 0) {
                ForEach(check.dangerSigns, id: \.self) { sign in
                    choice(sign) { go(.stop) }
                    RowDivider()
                }
            }
            main("None of these", id: "noDangerSigns") { go(.test(0)) }
            Text("This helps you find a direction. It's not a diagnosis, and it can't replace a physio.")
                .font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var stop: some View {
        VStack(alignment: .leading, spacing: 20) {
            Image(systemName: "stethoscope").font(.system(size: 40, weight: .light)).foregroundStyle(Theme.amber)
            title("Have this looked at first", "What you ticked needs a doctor, not an exercise. Call your GP today. In an emergency, call your local emergency number (112 in Europe).")
            main("Close", id: "closeStop") { dismiss() }
        }
    }

    private func test(_ test: BodyCheck.Test, _ index: Int) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            title(test.title, test.how)
            VStack(spacing: 0) {
                ForEach(Array(test.options.enumerated()), id: \.offset) { number, option in
                    choice(option.text, selected: answers[test.id] == number) {
                        answers[test.id] = number
                        go(index + 1 < check.tests.count ? .test(index + 1) : .result)
                    }
                    .accessibilityIdentifier("answer-\(number)")
                    RowDivider()
                }
            }
        }
    }

    @ViewBuilder
    private var result: some View {
        if let result = check.result(answers) {
            VStack(alignment: .leading, spacing: 24) {
                title(result.cause.title, result.isClear ? "Your answers fit this pattern best." : "Your answers fit this a little, but they're mixed.")
                    .accessibilityIdentifier("checkResult")
                info("WHAT IT IS", result.cause.plain)
                info("START WITH", result.cause.first)
                if let second = result.second { info("COULD ALSO BE", second.title) }
                if result.cause.needsPhysio || !result.isClear {
                    info("WORTH A VISIT", "A physio can feel and test what an app can't. Show them these answers.")
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("How much does it hurt when you use it?").font(.umbraWide(15, .medium)).foregroundStyle(Theme.mist)
                    PainScale(selected: pain ?? logged?.pain) { pain = $0 }
                }
                main(logged == nil ? "Save to my injury log" : "Update my injury log", id: "saveCheck", enabled: (pain ?? logged?.pain) != nil) {
                    model.logInjury(check.area, side: logged?.side ?? .both, pain: pain ?? logged?.pain ?? 0, finding: result.cause.title)
                    dismiss()
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 20) {
                title("Nothing stands out", "Your answers don't point one way. Log it, keep an eye on it, and see a physio if it stays.")
                main("Close", id: "closeResult") { dismiss() }
            }
        }
    }

    private var logged: Injury? { model.activeInjuries.first { $0.area == check.area } }

    // MARK: Pieces

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text).font(.umbraWide(26)).foregroundStyle(Theme.paper).fixedSize(horizontal: false, vertical: true)
            Text(detail).font(.umbraWide(15, .medium)).foregroundStyle(Theme.mist).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func choice(_ text: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(text).font(.umbraWide(16, .medium)).foregroundStyle(selected ? Theme.accent : Theme.paper).multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.mist.opacity(0.6))
            }
            .padding(.vertical, 17)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func info(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.umbraWide(10)).tracking(1.4).foregroundStyle(Theme.accent)
            Text(text).font(.umbraWide(15, .medium)).foregroundStyle(Theme.paper).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func main(_ text: String, id: String, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.umbraWide(16, .semibold)).foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(enabled ? Theme.accent : Theme.mist, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityIdentifier(id)
    }
}
