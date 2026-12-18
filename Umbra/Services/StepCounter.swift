import CoreMotion
import Foundation
import UmbraKit

/// Steps from the iPhone's motion chip (it keeps 7 days), for calories when the band isn't connected.
@MainActor
final class StepCounter {
    private let pedometer = CMPedometer()
    private(set) var steps: [DayKey: Int] = [:]
    /// Called when a day's count changes.
    var onChange: ((DayKey) -> Void)?

    static var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    /// Reads today and the last 6 days.
    func refresh(calendar: Calendar, now: Date = Date()) {
        guard Self.isAvailable, CMPedometer.authorizationStatus() != .denied else { return }
        let today = calendar.startOfDay(for: now)
        for offset in 0..<7 {
            guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
            let day = DayKey(start, calendar: calendar)
            pedometer.queryPedometerData(from: start, to: min(end, now)) { [weak self] data, error in
                if let error { AppLog.error("Steps: \(error.localizedDescription)", "steps") }
                guard let count = data?.numberOfSteps.intValue else { return }
                Task { @MainActor in
                    guard let self, self.steps[day] != count else { return }
                    self.steps[day] = count
                    self.onChange?(day)
                }
            }
        }
    }
}
