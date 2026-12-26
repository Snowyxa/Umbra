import BackgroundTasks
import Foundation
import UmbraKit

/// A second way to stay up to date. Normally the band's own messages wake Umbra in the background;
/// now and then iOS also gives it a short moment by itself (Background App Refresh), like WHOOP's app.
@MainActor
enum BackgroundRefresh {
    /// Also in project.yml, under BGTaskSchedulerPermittedIdentifiers.
    nonisolated static let identifier = "app.umbra.refresh"
    static weak var model: AppModel?

    /// Asks for the next moment. iOS decides when it really comes.
    static func schedule() {
        guard !AppModel.isUITesting else { return }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date().addingTimeInterval(BandPower.backgroundInterval)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func run() async {
        schedule()
        guard let model else { return }
        model.start()
        await model.band.backgroundRefresh()
        model.updateWidget()
    }
}
