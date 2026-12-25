import CoreMotion
import Foundation
import UmbraKit

/// Steps from the iPhone's motion chip (it keeps 7 days), for calories when the band isn't connected.
@MainActor
final class StepCounter {
    private let pedometer = CMPedometer()
    private(set) var steps: [DayKey: Int]
    /// Called once per refresh with the days whose count changed.
    var onChange: ((Set<DayKey>) -> Void)?
    private var isRefreshing = false
    private var lastRefresh = Date.distantPast
    /// With nobody looking, the band's data still comes in every 15 minutes. Steps can wait: the iPhone keeps a week of them.
    private static let quietInterval: TimeInterval = 6 * 3600

    private static let key = "umbra.steps"
    private static let keepDays = 90

    static var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    /// Starts with the counts from last time, so finished days don't count as changed on every launch.
    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Count].self, from: $0) } ?? []
        steps = Dictionary(saved.map { ($0.day, $0.steps) }, uniquingKeysWith: { $1 })
    }

    private struct Count: Codable {
        var day: DayKey
        var steps: Int
    }

    /// Reads today and the last 6 days.
    func refresh(calendar: Calendar, isQuiet: Bool, now: Date = Date()) {
        guard !isRefreshing, !isQuiet || now.timeIntervalSince(lastRefresh) > Self.quietInterval,
              Self.isAvailable, CMPedometer.authorizationStatus() != .denied else { return }
        isRefreshing = true
        lastRefresh = now
        Task { @MainActor in
            var changed = Set<DayKey>()
            let today = calendar.startOfDay(for: now)
            for offset in 0..<7 {
                guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                      let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
                let day = DayKey(start, calendar: calendar)
                guard let count = await stepCount(from: start, to: min(end, now)), steps[day] != count else { continue }
                steps[day] = count
                changed.insert(day)
            }
            isRefreshing = false
            guard !changed.isEmpty else { return }
            let kept = steps.sorted { $0.key < $1.key }.suffix(Self.keepDays).map { Count(day: $0.key, steps: $0.value) }
            if let data = try? JSONEncoder().encode(kept) { UserDefaults.standard.set(data, forKey: Self.key) }
            onChange?(changed)
        }
    }

    private func stepCount(from start: Date, to end: Date) async -> Int? {
        await withCheckedContinuation { (continuation: CheckedContinuation<Int?, Never>) in
            pedometer.queryPedometerData(from: start, to: end) { @Sendable data, error in
                if let error { AppLog.error("Steps: \(error.localizedDescription)", "steps") }
                continuation.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }
}
