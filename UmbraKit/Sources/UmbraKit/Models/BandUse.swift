import Foundation

/// What Umbra asked of the band since it was last charged. With `BatteryPace` this tells whether a battery that
/// goes down fast has to do with Umbra.
public struct BandUse: Codable, Equatable, Sendable {
    public private(set) var since: Date?
    public private(set) var downloads = 0
    private var liveSeconds: TimeInterval = 0
    private var liveStart: Date?

    public init() {}

    /// Umbra stopped without saying so: a stream that was on then says nothing about the time since.
    public mutating func forgetOpenStream() { liveStart = nil }

    /// Charging starts the count over.
    public mutating func charged(at now: Date) {
        let wasLive = liveStart != nil
        self = BandUse()
        since = now
        if wasLive { liveStart = now }
    }

    public mutating func live(_ isOn: Bool, at now: Date) {
        if since == nil { since = now }
        if isOn {
            if liveStart == nil { liveStart = now }
        } else if let start = liveStart {
            liveSeconds += max(0, now.timeIntervalSince(start))
            liveStart = nil
        }
    }

    public mutating func downloaded(at now: Date) {
        if since == nil { since = now }
        downloads += 1
    }

    /// Hours of live heart rate, the running stream included.
    public func liveHours(now: Date) -> Double {
        (liveSeconds + max(0, liveStart.map { now.timeIntervalSince($0) } ?? 0)) / 3600
    }

    /// "Live heart rate 1:20 h, 34 downloads in 2 days". Nil in the first hour.
    public func summary(now: Date) -> String? {
        guard let since, now.timeIntervalSince(since) >= 3600 else { return nil }
        let hours = now.timeIntervalSince(since) / 3600
        let days = Int((hours / 24).rounded())
        let span = hours < 36 ? "\(Int(hours.rounded())) hours" : "\(days) days"
        return "Live heart rate \(Format.hoursMinutes(liveHours(now: now))) h, \(downloads) download\(downloads == 1 ? "" : "s") in \(span)"
    }
}
