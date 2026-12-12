import SwiftUI
import UmbraKit

/// The dashboard: header, three rings, tonight's sleep, my day, stress and health numbers.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable {
        case calendar, profile, device, alarm
        var id: String { rawValue }
    }

    var body: some View {
        let dashboard = model.dashboard
        let summary = model.selectedSummary

        ScrollView {
            VStack(spacing: Theme.spacing) {
                HeaderBar(
                    initials: model.profile.initials,
                    streak: model.currentStreak,
                    title: model.dayTitle(),
                    canGoForward: model.navigator.canGoForward,
                    battery: BatteryIndicator(percent: model.band.status.batteryPercent, isCharging: model.band.status.isCharging),
                    isConnected: model.band.status.connection == .connected,
                    onProfile: { sheet = .profile },
                    onBack: { withAnimation(.snappy) { model.goBack() } },
                    onTitle: { sheet = .calendar },
                    onForward: { withAnimation(.snappy) { model.goForward() } },
                    onBand: { sheet = .device }
                )

                RingsRow(rings: dashboard.rings)
                    .padding(.top, 8)

                HStack(spacing: 10) {
                    if let bpm = model.band.status.liveHeartRate {
                        LiveHeartRatePill(bpm: bpm)
                    }
                    if dashboard.isDemo {
                        DemoPill()
                    }
                }

                if model.navigator.isShowingToday {
                    SleepCardView(card: model.sleepCard, goal: model.settings.sleepGoal) {
                        sheet = .alarm
                    }
                }

                SleepSummaryCard(line: dashboard.sleepLine, summary: summary)

                ActivitiesCard(activities: summary?.activities ?? [])

                StressCard(
                    points: visibleStress(summary),
                    day: model.selectedDay,
                    calendar: model.calendar
                )

                StatsGrid(stats: dashboard.stats)

                Text("Umbra · not medical advice")
                    .font(.caption2)
                    .foregroundStyle(Theme.mist.opacity(0.6))
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ink.ignoresSafeArea())
        .simultaneousGesture(
            DragGesture(minimumDistance: 40).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                withAnimation(.snappy) {
                    if value.translation.width > 0 { model.goBack() } else { model.goForward() }
                }
            }
        )
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .calendar: CalendarSheet()
            case .profile: ProfileSheet()
            case .device: DeviceSheet()
            case .alarm: AlarmSheet()
            }
        }
    }

    /// For today, only show stress up to now.
    private func visibleStress(_ summary: DaySummary?) -> [StressPoint] {
        guard let summary else { return [] }
        guard model.navigator.isShowingToday else { return summary.stress }
        let parts = model.calendar.dateComponents([.hour, .minute], from: Date())
        let minuteNow = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return summary.stress.filter { $0.minuteOfDay <= minuteNow }
    }
}

private struct LiveHeartRatePill: View {
    let bpm: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Theme.vermilion)
                .symbolEffect(.pulse)
            Text("\(bpm)")
                .font(.umbraNumber(15))
            Text("BPM")
                .umbraLabelStyle()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.card, in: Capsule())
        .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
        .foregroundStyle(Theme.paper)
    }
}

private struct DemoPill: View {
    var body: some View {
        Text("DEMO DATA")
            .umbraLabelStyle()
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(Capsule().stroke(Theme.hairline, lineWidth: 0.5))
            .accessibilityLabel("Showing demo data until your band has recorded a day")
            .accessibilityIdentifier("demoPill")
    }
}
