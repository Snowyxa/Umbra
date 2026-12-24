import SwiftUI
import UmbraKit

/// Training → VO₂ max: where you are, one session that raises it, and whether today suits it.
struct CardioView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let plan = model.cardioPlan
        VStack(spacing: 0) {
            BackBar(title: "VO₂ MAX") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 40) {
                    number(plan)
                    today(plan)
                    session(plan)
                    week(plan)
                    check
                    Text("Chest pain, dizziness or a heart condition? Stop, and ask a doctor before training this hard.")
                        .font(.umbraWide(13, .medium))
                        .foregroundStyle(Theme.mist)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    private func number(_ plan: CardioPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(plan.value.map { "\($0)" } ?? "—")
                .font(.umbraNumber(64))
                .foregroundStyle(Theme.paper)
                .accessibilityIdentifier("vo2Value")
            if !plan.calibration.isDone {
                Text("Calibrating: \(plan.calibration.text)")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            line("The middle for your age is \(plan.average).")
            line("How much oxygen your body can use when you go all out. Higher means you tire later. Yours is an estimate from your heart rate, so watch the direction, not the exact number.")
        }
    }

    private func today(_ plan: CardioPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TrainingTitle("TODAY")
            Label(plan.today, systemImage: plan.isGoodDay ? "checkmark" : "moon")
                .font(.umbraWide(15, .medium))
                .foregroundStyle(plan.isGoodDay ? Theme.connected : Theme.amber)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func session(_ plan: CardioPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TrainingTitle("THE SESSION · 4 × 4 · \(CardioPlan.sessionMinutes) MIN")
            line("Run, cycle or row. Running uphill is easiest on the knees.")
            VStack(spacing: 0) {
                ForEach(plan.steps) { step in
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(step.title)
                                .font(.umbraWide(15, .semibold))
                                .foregroundStyle(Theme.paper)
                            Text(step.detail)
                                .font(.umbraWide(13, .medium))
                                .foregroundStyle(Theme.mist)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Text("\(step.heartRate.lowerBound)–\(step.heartRate.upperBound)")
                            .font(.umbraNumber(18))
                            .foregroundStyle(step.title == "Hard" ? Theme.accent : Theme.paper)
                        Text("bpm")
                            .font(.umbraWide(12, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                    .padding(.vertical, 14)
                    .accessibilityElement(children: .combine)
                    if step.id != plan.steps.last?.id { RowDivider() }
                }
            }
        }
    }

    private func week(_ plan: CardioPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TrainingTitle("THIS WEEK")
            line("\(plan.hardMinutes) min very hard, \(plan.easyMinutes) min easy to steady.")
            line("Start with one session a week. Two is plenty next to sport and gym. Give it 8 weeks.")
        }
    }

    private var check: some View {
        VStack(alignment: .leading, spacing: 10) {
            TrainingTitle("CHECK IT FOR REAL")
            line("Warm up, then run as far as you can in 12 minutes. Do it again after 8 weeks.")
            VStack(spacing: 0) {
                ForEach([2400, 2700, 3000, 3300], id: \.self) { metres in
                    HStack {
                        Text("\(metres) m").foregroundStyle(Theme.mist)
                        Spacer()
                        Text("\(CardioPlan.cooper(metres: Double(metres)))").foregroundStyle(Theme.paper)
                    }
                    .font(.umbraNumber(16))
                    .padding(.vertical, 8)
                }
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.umbraWide(15, .medium))
            .foregroundStyle(Theme.mist)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}
