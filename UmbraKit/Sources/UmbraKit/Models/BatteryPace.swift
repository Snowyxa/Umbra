import Foundation

/// How fast the band's battery goes down since it was last charged, to tell how long a full charge lasts.
public struct BatteryPace: Codable, Equatable, Sendable {
    private var startPercent: Double?
    private var startTime: Date?
    private var lowestPercent: Double?
    private var lowestTime: Date?

    /// Too little time or too small a drop says nothing yet.
    static let minimumTime: TimeInterval = 12 * 3600
    static let minimumDrop = 3.0

    public init() {}

    public mutating func add(percent: Double, isCharging: Bool, at time: Date) {
        if isCharging {
            self = BatteryPace()
            return
        }
        // Going up without a "charging" message: it was charged while Umbra wasn't connected.
        // One percent up is only rounding.
        guard let lowest = lowestPercent, percent <= lowest + 1 else {
            startPercent = percent
            startTime = time
            lowestPercent = percent
            lowestTime = time
            return
        }
        if percent < lowest {
            lowestPercent = percent
            lowestTime = time
        }
    }

    /// Days from full to empty at this pace. Nil until enough was measured.
    public var daysPerCharge: Double? {
        guard let startPercent, let startTime, let lowestPercent, let lowestTime else { return nil }
        let time = lowestTime.timeIntervalSince(startTime), drop = startPercent - lowestPercent
        guard time >= Self.minimumTime, drop >= Self.minimumDrop else { return nil }
        return time / 86_400 * 100 / drop
    }
}
