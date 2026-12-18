import SwiftUI

@main
struct UmbraApp: App {
    @State private var model = AppModel()
    @State private var showSplash = AppModel.showsSplash
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppLog.start()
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
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        AppLog.markOpen(true)
                        model.refreshToday()
                        model.refreshLocalModel()
                        model.kitchen.reload()
                        Task { await model.kitchen.improveRecipes() }
                        model.location.refresh()
                    } else if phase == .background {
                        AppLog.markOpen(false)
                        model.appWentToBackground()
                        model.readings.flush()
                    }
                }
        }
    }
}
