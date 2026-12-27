import Charts
import SwiftUI
import UmbraKit

/// Profile → Data and help → Battery and phone: how long the band lasts, and what Umbra asks of the iPhone.
struct LoadView: View {
    @Environment(AppModel.self) private var model
    @State private var phone: PhoneLog.Week?

    var body: some View {
        SettingsPage(title: "BATTERY AND PHONE") {
            band
            if let phone { iPhone(phone) }
        }
        .onAppear {
            model.phone.measure()
            phone = model.phone.log.week(endingOn: DayKey(Date(), calendar: model.calendar), calendar: model.calendar)
        }
    }

    @ViewBuilder
    private var band: some View {
        let log = model.band.batteryLog
        let average = log.average
        ProfileSection(title: "YOUR BAND") {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(average.map { "\(Int($0.days.rounded()))" } ?? Format.missing)
                    .font(.umbraNumber(52))
                    .foregroundStyle(Theme.paper)
                Text("days on a full charge")
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.mist)
            }
            .padding(.top, 12)
            Text(average.map { "Your average, over \(Insights.duration($0.measuredDays * 24)) of wearing it. WHOOP says 14 days." }
                ?? "Umbra needs about a day of wearing it to know. WHOOP says 14 days.")
                .settingNote()
            if let average, let percent = model.band.status.batteryPercent {
                RowDivider()
                LoadRow(title: "Left now", value: "about \(Self.days(average.days * percent / 100))")
            }
            let bars = log.dropPerDay(last: 14)
            if bars.count >= 2 {
                RowDivider()
                Text("Percent used per 24 hours")
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 16)
                Chart(bars) { bar in
                    BarMark(x: .value("Day", String(bar.day.suffix(2))), y: .value("Percent", bar.percent), width: .fixed(10))
                        .foregroundStyle(Theme.accent)
                        .cornerRadius(3)
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(Theme.hairline)
                        AxisValueLabel().foregroundStyle(Theme.mist)
                    }
                }
                .chartXAxis { AxisMarks { _ in AxisValueLabel().foregroundStyle(Theme.mist) } }
                .frame(height: 130)
                .padding(.vertical, 12)
            }
        }
    }

    private func iPhone(_ week: PhoneLog.Week) -> some View {
        ProfileSection(title: "YOUR IPHONE, A NORMAL DAY") {
            LoadRow(title: "Umbra on screen", value: Self.time(week.open))
            RowDivider()
            LoadRow(title: "Working in the background", value: Self.time(week.workClosed))
            RowDivider()
            LoadRow(title: "Memory in the background", value: week.memoryClosed > 0 ? "\(Int(week.memoryClosed)) MB" : Format.missing)
            RowDivider()
            LoadRow(title: "Downloads from the band", value: "\(Int(week.downloads.rounded())) · \(Self.time(week.downloading))")
            RowDivider()
            LoadRow(title: "Coach AI in memory", value: model.localModel.isInMemory ? "Now" : week.ai > 0 ? Self.time(week.ai) : "Never")
            Text("Averages of the last 7 days. The Coach's AI only wakes up when you ask it something. How much battery each app takes is in the iPhone's Settings → Battery: iOS doesn't tell apps that.")
                .settingNote()
        }
    }

    static func days(_ days: Double) -> String {
        days < 1 ? "\(max(1, Int((days * 24).rounded()))) h" : "\(Int(days.rounded())) \(Int(days.rounded()) == 1 ? "day" : "days")"
    }

    private static func time(_ seconds: TimeInterval) -> String {
        seconds < 90 ? "\(Int(seconds.rounded())) s" : Insights.duration(seconds / 3600)
    }
}

private struct LoadRow: View {
    let title: String
    let value: String

    var body: some View {
        ProfileRow(title: title) {
            Text(value)
                .font(.umbraWide(15, .medium))
                .foregroundStyle(Theme.mist)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
