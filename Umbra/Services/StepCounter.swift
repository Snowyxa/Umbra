import CoreMotion
import Foundation
import UmbraKit

/// Your steps: the iPhone's motion chip (it keeps 7 days), plus the ones only the band saw (`BandSteps`).
@MainActor
final class StepCounter {
    private let pedometer = CMPedometer()
    private(set) var steps: [DayKey: Int] = [:]
    /// Called once per refresh with the days whose count changed.
    var onChange: ((Set<DayKey>) -> Void)?
    private var counts: [DayKey: Count]
    private let band: BodyStore
    private var isRefreshing = false
    private var lastRefresh = Date.distantPast
    /// With nobody looking, the band's data still comes in every half hour. Steps can wait: the iPhone keeps a week of them.
    private static let quietInterval: TimeInterval = 6 * 3600

    private static let key = "umbra.steps"
    private static let keepDays = 90

    static var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    /// Starts with the counts from last time, so finished days don't count as changed on every launch.
    init(band: BodyStore) {
        self.band = band
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Count].self, from: $0) } ?? []
        counts = Dictionary(saved.map { ($0.day, $0) }, uniquingKeysWith: { $1 })
        steps = counts.mapValues(\.steps)
    }

    private struct Count: Codable, Equatable {
        var day: DayKey
        /// What Umbra shows.
        var steps: Int
        /// The iPhone's own count. nil in counts from before the band joined in.
        var phone: Int?
        /// The hours in which the band saw you walk.
        var hours: [BandSteps.Hour]?
        /// How big the band's file was: the same size means nothing new.
        var bandBytes: Int?
    }

    /// Reads today and the last 6 days.
    func refresh(calendar: Calendar, isQuiet: Bool, now: Date = Date()) {
        guard !isRefreshing, !isQuiet || now.timeIntervalSince(lastRefresh) > Self.quietInterval,
              Self.isAvailable, CMPedometer.authorizationStatus() != .denied else { return }
        isRefreshing = true
        lastRefresh = now
        Task { @MainActor in
            defer { isRefreshing = false }
            let before = counts
            let today = calendar.startOfDay(for: now)
            let band = band
            let sizes = await Task.detached(priority: .utility) { band.extraSizes() }.value
            var week: [DayKey] = []
            for offset in 0..<7 {
                guard let start = calendar.date(byAdding: .day, value: -offset, to: today),
                      let next = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
                let day = DayKey(start, calendar: calendar), end = min(next, now)
                guard let phone = await stepCount(from: start, to: end) else { continue }
                week.append(day)
                let old = counts[day]
                // Nothing new from either: don't ask the iPhone about every hour again.
                if let old, old.phone == phone, old.bandBytes == sizes[day] { continue }
                var count = Count(day: day, steps: old?.steps ?? phone, phone: phone, hours: old?.hours, bandBytes: old?.bandBytes)
                if let bytes = sizes[day], let hours = await compared(from: start, to: end) {
                    count.hours = hours
                    count.bandBytes = bytes
                }
                counts[day] = count
            }
            // Learned from every day that's kept, but only the days the iPhone still knows can change.
            let countsPerStep = BandSteps.countsPerStep(counts.values.flatMap { $0.hours ?? [] })
            for day in week {
                guard let count = counts[day], let phone = count.phone else { continue }
                counts[day]?.steps = BandSteps.total(phone: phone, hours: count.hours ?? [], countsPerStep: countsPerStep)
            }
            guard counts != before else { return }
            let kept = counts.values.sorted { $0.day < $1.day }.suffix(Self.keepDays)
            if let data = try? JSONEncoder().encode(Array(kept)) { UserDefaults.standard.set(data, forKey: Self.key) }
            let changed = Set(week.filter { counts[$0]?.steps != steps[$0] })
            steps = counts.mapValues(\.steps)
            if !changed.isEmpty { onChange?(changed) }
        }
    }

    /// The hours in which the band saw you walk, with what the iPhone counted in each. nil when the iPhone doesn't answer.
    private func compared(from start: Date, to end: Date) async -> [BandSteps.Hour]? {
        let band = band
        let counted = await Task.detached(priority: .utility) {
            BandSteps.hours(band.extras(from: start, to: end), from: start, to: end)
        }.value
        var hours: [BandSteps.Hour] = []
        for (index, count) in counted.enumerated() where count >= BandSteps.worthAsking {
            let from = start.addingTimeInterval(Double(index) * 3600)
            guard let phone = await stepCount(from: from, to: min(from.addingTimeInterval(3600), end)) else { return nil }
            hours.append(.init(phone: phone, band: count))
        }
        return hours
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
