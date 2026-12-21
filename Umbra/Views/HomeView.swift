import SwiftUI
import UmbraKit

/// The dashboard: header, three rings, tonight's sleep, my day, stress and health numbers.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?
    @State private var showProfile = false
    @State private var showMonitor = false
    @State private var showBand = false
    @State private var showPlanner = false
    @State private var editing: ActivityEditorView.Target?
    @State private var detail: MetricDetail?
    @State private var showBrief = false
    @State private var metric: DashboardMetric?
    @State private var showCustomize = false
    /// The sync box after you let go: stays while syncing, then shows the result ~2 s.
    @State private var syncBox: SyncBanner.Phase?
    @State private var syncTask: Task<Void, Never>?

    enum Sheet: String, Identifiable {
        case calendar
        var id: String { rawValue }
    }

    /// The banner fades in as it comes out from under the status bar.
    nonisolated static func bannerOpacity(top: CGFloat) -> Double {
        Double(min(1, max(0, (top - 40) / 40)))
    }

    var body: some View {
        let dashboard = model.dashboard
        let summary = model.selectedSummary

        NavigationStack {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                // Sits just above the header: pulling the page down uncovers it, like WHOOP.
                Color.clear
                    .frame(height: 0)
                    .overlay(alignment: .bottom) {
                        if syncBox == nil {
                            SyncBanner(phase: model.syncBannerPhase)
                                .padding(.bottom, 14)
                                .fixedSize(horizontal: false, vertical: true)
                                .visualEffect { content, proxy in
                                    content.opacity(Self.bannerOpacity(top: proxy.frame(in: .global).minY))
                                }
                                .allowsHitTesting(false)
                                .accessibilityIdentifier("syncBanner")
                        }
                    }

                // After you let go the box drops in and pushes the page down, until the sync is done.
                if let syncBox {
                    SyncBanner(phase: syncBox)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .accessibilityIdentifier("syncBannerOpen")
                }

                HeaderBar(
                    initials: model.profile.initials,
                    streak: model.currentStreak,
                    title: model.dayTitle(),
                    canGoForward: model.navigator.canGoForward,
                    battery: BatteryIndicator(percent: model.band.status.batteryPercent, isCharging: model.band.status.isCharging),
                    isConnected: model.band.status.connection == .connected,
                    isSyncing: model.band.bandHasMore,
                    onProfile: { showProfile = true },
                    onBack: { withAnimation(.snappy) { model.goBack() } },
                    onTitle: { sheet = .calendar },
                    onForward: { withAnimation(.snappy) { model.goForward() } },
                    onBand: { showBand = true }
                )

                RingsRow(rings: dashboard.rings) { index in
                    detail = [.sleep, .recovery, .strain][index]
                }
                .padding(.top, 8)

                if model.navigator.isShowingToday {
                    MonitorTiles(state: model.healthState,
                                 onStress: { detail = .stress },
                                 onHealth: { showMonitor = true })
                }

                HStack(spacing: 10) {
                    if let bpm = model.band.status.liveHeartRate {
                        // Tap the live number for the full Health Monitor.
                        Button { showMonitor = true } label: { LiveHeartRatePill(bpm: bpm) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("liveHeartRatePill")
                    }
                    if dashboard.isDemo {
                        DemoPill()
                    }
                }

                if model.navigator.isShowingToday, let note = model.dailyNote {
                    Button { showBrief = true } label: { BriefCard(note: note) }
                        .buttonStyle(.plain)
                }

                if model.navigator.isShowingToday {
                    SleepCardView(card: model.sleepCard, goal: model.settings.sleepGoal) {
                        showPlanner = true
                    }
                }

                Button { detail = .sleep } label: {
                    SleepSummaryCard(line: dashboard.sleepLine, summary: summary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sleepSummaryCard")

                ActivitiesCard(
                    activities: summary?.activities ?? [],
                    onAdd: { editing = .new(model.selectedDay) },
                    onSelect: { editing = .existing($0) }
                )

                Button { detail = .stress } label: {
                    StressCard(
                        points: visibleStress(summary),
                        bands: StressBands.make(day: model.selectedDay, summary: summary, calendar: model.calendar),
                        day: model.selectedDay,
                        calendar: model.calendar,
                        nowMinute: model.navigator.isShowingToday ? minuteNow : nil,
                        uses24Hour: AppModel.uses24HourClock
                    )
                }
                .buttonStyle(.plain)

                Button { detail = .trends } label: {
                    StrainRecoveryWeekCard(days: model.strainRecoveryWeek, selected: model.selectedDay, calendar: model.calendar)
                }
                .buttonStyle(.plain)

                MyDashboardSection(
                    rows: model.dashboardRows,
                    onCustomize: { showCustomize = true },
                    onSelect: { metric = $0 }
                )

                Text("Umbra · not medical advice")
                    .font(.caption2)
                    .foregroundStyle(Theme.mist.opacity(0.6))
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        // Letting go starts the sync; the page's own spinner goes away at once and the black box
        // takes over (it stays in the page, so the page doesn't jump back up while it syncs).
        .refreshable { startSync() }
        .safeAreaInset(edge: .top, spacing: 0) {
            if AppModel.showsPulledBanner { Color.clear.frame(height: 90) }
        }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .calendar: CalendarSheet()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: model.tabReselected[.home]) {
            showProfile = false
            showMonitor = false
        }
        .navigationDestination(isPresented: $showMonitor) {
            HealthMonitorView()
        }
        .navigationDestination(isPresented: $showProfile) {
            ProfileView()
        }
        .fullScreenCover(isPresented: $showBand) {
            BandView()
        }
        .fullScreenCover(isPresented: $showPlanner) {
            SleepPlannerView()
        }
        .fullScreenCover(item: $editing) { target in
            ActivityEditorView(target: target) { editing = nil }
        }
        .fullScreenCover(item: $detail) { metric in
            MetricDetailView(metric: metric)
        }
        .fullScreenCover(item: $metric) { metric in
            DashboardMetricView(metric: metric)
        }
        .sheet(isPresented: $showCustomize) {
            CustomizeDashboardView()
        }
        .fullScreenCover(isPresented: $showBrief) {
            if let note = model.dailyNote {
                BriefView(note: note) { question in model.askFromElsewhere(question) }
            }
        }
        }
    }

    /// WHOOP's sync box: orange while syncing (with when it last synced), then green "Data caught up"
    /// with the time it synced to for 2 seconds, then it folds away.
    private func startSync() {
        guard syncTask == nil else { return }
        withAnimation(.snappy(duration: 0.35)) { syncBox = .syncing(lastSynced: model.lastSyncedPhrase) }
        syncTask = Task { @MainActor in
            await model.syncNow()
            // Stays until the band has sent everything (at most 3 minutes).
            var waited = 0
            while waited < 1800, model.band.isSyncing || model.band.bandHasMore {
                try? await Task.sleep(for: .milliseconds(100))
                waited += 1
            }
            let done: SyncBanner.Phase = model.syncStatus.state == .caughtUp
                ? .caughtUp(time: model.band.status.lastSync.map(model.clock) ?? model.clock(Date()))
                : model.syncBannerPhase
            withAnimation(.snappy(duration: 0.3)) { syncBox = done }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeInOut(duration: 0.4)) { syncBox = nil }
            syncTask = nil
        }
    }

    private var minuteNow: Int {
        let parts = model.calendar.dateComponents([.hour, .minute], from: Date())
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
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
                .foregroundStyle(Theme.accent)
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
