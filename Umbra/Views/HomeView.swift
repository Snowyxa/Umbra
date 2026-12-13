import SwiftUI
import UmbraKit

/// The dashboard: header, three rings, tonight's sleep, my day, stress and health numbers.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?
    @State private var showProfile = false
    @State private var showBand = false
    @State private var pull: CGFloat = 0
    @State private var bannerPinned = false
    @State private var syncTriggered = false

    /// How far to pull down before a sync starts.
    private let syncPullDistance: CGFloat = 90

    enum Sheet: String, Identifiable {
        case calendar, alarm
        var id: String { rawValue }
    }

    var body: some View {
        let dashboard = model.dashboard
        let summary = model.selectedSummary

        NavigationStack {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                GeometryReader { geometry in
                    Color.clear.preference(key: PullOffsetKey.self, value: geometry.frame(in: .named("homeScroll")).minY)
                }
                .frame(height: 0)

                HeaderBar(
                    initials: model.profile.initials,
                    streak: model.currentStreak,
                    title: model.dayTitle(),
                    canGoForward: model.navigator.canGoForward,
                    battery: BatteryIndicator(percent: model.band.status.batteryPercent, isCharging: model.band.status.isCharging),
                    isConnected: model.band.status.connection == .connected,
                    onProfile: { showProfile = true },
                    onBack: { withAnimation(.snappy) { model.goBack() } },
                    onTitle: { sheet = .calendar },
                    onForward: { withAnimation(.snappy) { model.goForward() } },
                    onBand: { showBand = true }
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
        .coordinateSpace(name: "homeScroll")
        .onPreferenceChange(PullOffsetKey.self) { offset in
            pull = offset
            if offset > syncPullDistance && !syncTriggered {
                syncTriggered = true
                startSync()
            } else if offset < 10 {
                syncTriggered = false
            }
        }
        .overlay(alignment: .top) {
            if bannerPinned || pull > 12 {
                SyncBanner(status: model.syncStatus, isSyncing: model.band.isSyncing)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .opacity(bannerPinned ? 1 : Double(min(1, max(0, (pull - 12) / 50))))
                    .offset(y: bannerPinned ? 0 : min(0, pull / 3 - 24))
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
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
            case .alarm: AlarmSheet()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $showProfile) {
            ProfileView()
        }
        .navigationDestination(isPresented: $showBand) {
            BandView()
        }
        }
    }

    /// Pull-to-sync: keep the banner on screen while syncing and for a moment after.
    private func startSync() {
        withAnimation(.snappy) { bannerPinned = true }
        Task {
            await model.syncNow()
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.easeOut(duration: 0.4)) { bannerPinned = false }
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
                .foregroundStyle(Theme.violet)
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
