import SwiftUI
import UmbraKit

/// The dashboard: header, three rings, tonight's sleep, my day, stress and health numbers.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showCalendar = false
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
                // Sits just above the page, behind the header: pulling the page down uncovers it, like WHOOP.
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

                RingsRow(rings: dashboard.rings) { index in
                    detail = [.sleep, .recovery, .strain][index]
                }
                .padding(.top, 8)

                if let note = dashboard.recoveryNote {
                    Button { detail = .recovery } label: {
                        Text(note)
                            .font(.umbraWide(12, .medium))
                            .foregroundStyle(Theme.mist)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("recoveryNote")
                }

                if model.navigator.isShowingToday {
                    MonitorTiles(state: model.healthState,
                                 onStress: { detail = .stress },
                                 onHealth: { showMonitor = true })
                }

                HStack(spacing: 10) {
                    // Tap the live number for the full Health Monitor.
                    LiveHeartRateButton { showMonitor = true }
                    if dashboard.isDemo {
                        DemoPill()
                    }
                }

                if model.navigator.isShowingToday, let note = model.dailyNote {
                    Button { showBrief = true } label: { BriefCard(note: note) }
                        .buttonStyle(.plain)
                }

                if model.navigator.isShowingToday, model.settings.checkInEnabled {
                    // A new day gets a new card.
                    CheckInCard(day: model.today).id(model.today)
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
                        uses24Hour: AppModel.uses24HourClock,
                        calibration: summary?.calibration(Calibration.stressNights)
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
        .hidesBarOnScroll()
        // On top of the page, not in it: while a page slides back after a pull or a scroll, iOS uses the first tap
        // to stop it, and the profile button seemed dead. The sync box waits behind it.
        .safeAreaInset(edge: .top, spacing: 0) {
            HeaderBar(
                initials: model.profile.initials,
                streak: model.currentStreak,
                title: model.dayTitle(),
                canGoForward: model.canGoForward,
                battery: BatteryIndicator(percent: model.band.status.batteryPercent, isCharging: model.band.status.isCharging),
                isConnected: model.band.link != .disconnected,
                dot: model.syncStatus.dot,
                onProfile: { showProfile = true },
                onBack: { withAnimation(.snappy) { model.goBack() } },
                onTitle: { showCalendar = true },
                onForward: { withAnimation(.snappy) { model.goForward() } },
                onBand: { showBand = true }
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
            .background(Theme.ink.ignoresSafeArea(edges: .top))
        }
        // Letting go starts the sync; the page's own spinner goes away at once and the black box
        // takes over (it stays in the page, so the page doesn't jump back up while it syncs).
        .refreshable { startSync() }
        .background(Theme.ink.ignoresSafeArea())
        .sheet(isPresented: $showCalendar) { CalendarSheet() }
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

    /// WHOOP's sync box. Already caught up (the usual case): green straight away, and anything newer
    /// is fetched quietly. A real gap: orange with the turning ring until it's filled, then green.
    private func startSync() {
        guard syncTask == nil else { return }
        let caughtUp = model.syncStatus.state == .caughtUp
        withAnimation(.snappy(duration: 0.35)) {
            syncBox = caughtUp ? model.syncBannerPhase : .syncing(lastSynced: model.lastSyncedPhrase)
        }
        syncTask = Task { @MainActor in
            if caughtUp {
                Task { await model.syncNow() }
            } else {
                await model.syncNow()
                // Stays until the band has sent everything (at most 3 minutes).
                var waited = 0
                while waited < 720, model.syncStatus.state == .syncing {
                    try? await Task.sleep(for: .milliseconds(250))
                    waited += 1
                }
                withAnimation(.snappy(duration: 0.3)) { syncBox = model.syncBannerPhase }
            }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeInOut(duration: 0.4)) { syncBox = nil }
            syncTask = nil
        }
    }

    /// For today, only show stress up to now.
    private func visibleStress(_ summary: DaySummary?) -> [StressPoint] {
        guard let summary else { return [] }
        guard model.navigator.isShowingToday, let now = model.minuteOfToday else { return summary.stressLine }
        return summary.stressLine.filter { $0.minuteOfDay <= now }
    }
}

/// Reads the live number itself, so a new heartbeat redraws this pill and not the whole page.
private struct LiveHeartRateButton: View {
    let open: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        if let bpm = model.band.liveHeartRate {
            Button(action: open) { LiveHeartRatePill(bpm: bpm, beating: model.visibleTab == .home) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("liveHeartRatePill")
        }
    }
}

private struct LiveHeartRatePill: View {
    let bpm: Int
    /// Only pulses while you can see it.
    let beating: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "heart.fill")
                .foregroundStyle(Theme.accent)
                .symbolEffect(.pulse, isActive: beating)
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
