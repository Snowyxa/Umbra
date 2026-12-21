import SwiftUI

@main
struct UmbraApp: App {
    @State private var model: AppModel
    @State private var showSplash = AppModel.showsSplash
    @State private var restoredFrom: Date?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.start()
        // Before anything loads: a fresh install puts your data back from the Keychain.
        BackupService.restoreIfFreshInstall()
        _restoredFrom = State(initialValue: BackupService.takeRestoredDate())
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                if showSplash {
                    SplashView {
                        withAnimation(.easeInOut(duration: 0.5)) { showSplash = false }
                    }
                    .transition(.opacity)
                    .zIndex(1)
                }
            }
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .task { model.start() }
                .alert("Welcome back", isPresented: Binding(get: { restoredFrom != nil && !showSplash }, set: { if !$0 { restoredFrom = nil } })) {
                    Button("OK") { restoredFrom = nil }
                } message: {
                    Text("Your profile, body, settings, training and recipes were put back from your backup of \((restoredFrom ?? Date()).formatted(date: .abbreviated, time: .shortened)).")
                }
                // The Share sheet's way in when the shared folder isn't there: umbra://save?link=…
                .onOpenURL { url in
                    guard url.scheme == "umbra", url.host == "save",
                          let link = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "link" })?.value
                    else { return }
                    model.kitchen.receive(link)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        AppLog.markOpen(true)
                        model.appBecameActive()
                        model.refreshLocalModel()
                        model.kitchen.reload()
                        Task {
                            // First what you shared, then the AI's second look at new recipes.
                            await model.kitchen.importShared()
                            await model.kitchen.improveRecipes()
                        }
                        model.location.refresh()
                    } else if phase == .background {
                        AppLog.markOpen(false)
                        model.appWentToBackground()
                        model.readings.flush()
                        BackupService.backUpIfDue()
                    }
                }
        }
    }
}
