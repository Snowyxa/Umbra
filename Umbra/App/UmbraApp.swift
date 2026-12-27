import SwiftUI

@main
struct UmbraApp: App {
    @State private var model: AppModel
    @State private var showSplash = AppModel.showsSplash
    /// The pages wait until the logo is on screen: building them first kept the screen empty for seconds.
    @State private var showPages = !AppModel.showsSplash
    @State private var restoredFrom: Date?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.start()
        #if targetEnvironment(simulator)
        // Every UI test starts as a brand-new app: nothing left over from the test (or the try) before it.
        // Only in the simulator, so this can never touch real data on a phone.
        if AppModel.isUITesting, let domain = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: domain)
        }
        #endif
        if AppModel.skipsAnimations { UIView.setAnimationsEnabled(false) }
        Self.removeOldExports()
        // Before anything loads: a fresh install puts your data back from the Keychain.
        BackupService.restoreIfFreshInstall()
        _restoredFrom = State(initialValue: BackupService.takeRestoredDate())
        let model = AppModel()
        _model = State(initialValue: model)
        BackgroundRefresh.model = model
    }

    /// Files made for the share sheet hold health data: they don't stay behind after sharing. The same for a
    /// recording for the Coach that was cut off. Only at launch, so never one that's still being made.
    private static func removeOldExports() {
        let files = FileManager.default
        let folder = files.temporaryDirectory
        for name in (try? files.contentsOfDirectory(atPath: folder.path)) ?? []
        where name.hasPrefix("umbra-day-") || name.hasPrefix("umbra-stats-") || name.hasPrefix("Umbra log ") || name.hasPrefix("Umbra Backup ") || name == "dictation.m4a" {
            try? files.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    private func cameToFront() {
        AppLog.markOpen(true)
        model.appBecameActive()
        model.refreshLocalModel()
        model.kitchen.reload()
        Task {
            // First what you shared. Only then there's something for the AI to read; the rest waits until you open Kitchen.
            let before = model.kitchen.recipes.count
            await model.kitchen.importShared()
            if model.kitchen.recipes.count > before { await model.kitchen.improveRecipes() }
        }
        if !model.needsSetup { model.location.refresh() }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                if showPages {
                    if model.needsSetup { SetupView() } else { RootView() }
                }
                if showSplash {
                    SplashView {
                        withAnimation(.easeInOut(duration: 0.5)) { showSplash = false }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
                .environment(model)
                // UI tests look at the result, not at the way there: no waiting for animations.
                .transaction { if AppModel.skipsAnimations { $0.animation = nil; $0.disablesAnimations = true } }
                .preferredColorScheme(Theme.colorScheme)
                .tint(Theme.accent)
                .task {
                    ThemeStore.shared.applyToWindows()
                    if !showPages {
                        // One moment to hand the startup animation to iOS. From then on it plays by itself,
                        // however busy Umbra is.
                        try? await Task.sleep(for: .milliseconds(320))
                    }
                    model.start()
                    if !showPages {
                        if UIApplication.shared.applicationState == .active { cameToFront() }
                        showPages = true
                    }
                }
                .alert("Welcome back", isPresented: Binding(get: { restoredFrom != nil && !showSplash }, set: { if !$0 { restoredFrom = nil } })) {
                    Button("OK") { restoredFrom = nil }
                } message: {
                    Text("Your profile, body, settings, training and recipes were put back from your backup of \((restoredFrom ?? Date()).formatted(date: .abbreviated, time: .shortened)).")
                }
                // The Share sheet's way in when the shared folder isn't there: umbra://save?link=…
                .onOpenURL { url in
                    // Any app or web page can open this address, so it only works when it's really needed.
                    guard !SharedContainer.isShared, url.scheme == "umbra", url.host == "save",
                          let link = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "link" })?.value
                    else { return }
                    model.kitchen.receive(link)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // At launch this waits for the logo (see `task` above).
                        if showPages { cameToFront() }
                    } else if phase == .background {
                        AppLog.markOpen(false)
                        model.appWentToBackground()
                        model.readings.flush()
                        BackupService.backUpIfDue()
                        BackgroundRefresh.schedule()
                    }
                }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.run()
        }
    }
}
