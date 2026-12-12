import SwiftUI

@main
struct UmbraApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Theme.vermilion)
                .task { model.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        model.refreshToday()
                        model.location.refresh()
                    }
                }
        }
    }
}
