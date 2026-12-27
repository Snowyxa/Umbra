import Foundation

/// The two numbers the band works out by itself and keeps in its history record: steps and blood oxygen.
/// Offsets count from the packet type byte, like the ones in `BodySampleDecoder`. Other projects worked them out on real
/// WHOOP 5 bands (docs/ACKNOWLEDGEMENTS.md):
/// - bytes 49–50: a counter that goes up with every step and starts over after 65 535. It never resets at midnight.
/// - byte 55: what you're doing. 1 walking, 2 running, anything else is not sure.
/// - byte 74: blood oxygen in %, only while you sleep and only for 30 seconds every 20 minutes. Outside 70–100 it's a
///   code of the band and not a percentage. Not proven on every band, so Umbra calls it experimental.
public struct BandExtra: Equatable, Sendable {
    public var time: Date
    public var counter: UInt16
    public var isMovingOnFoot: Bool
    /// 70–100, or nil when the band didn't measure in this second.
    public var oxygen: UInt8?

    public init(time: Date, counter: UInt16, isMovingOnFoot: Bool, oxygen: UInt8? = nil) {
        self.time = time
        self.counter = counter
        self.isMovingOnFoot = isMovingOnFoot
        self.oxygen = oxygen
    }

    static func read(_ payload: [UInt8], time: Date) -> BandExtra? {
        guard payload.count > 74, let counter = payload.uint16LE(at: 49) else { return nil }
        return BandExtra(time: time, counter: counter, isMovingOnFoot: payload[55] == 1 || payload[55] == 2,
                         oxygen: (70...100).contains(payload[74]) ? payload[74] : nil)
    }

    /// Only the seconds that say something new: the counter moved, or there's blood oxygen. Oldest first, one per second.
    /// Most of a day you don't walk, so this keeps the files tiny.
    public static func worthKeeping(_ extras: [BandExtra]) -> [BandExtra] {
        var bySecond: [Int: BandExtra] = [:]
        for extra in extras { bySecond[Int(extra.time.timeIntervalSince1970)] = extra }
        var last: UInt16?
        return bySecond.keys.sorted().compactMap { second in
            guard let extra = bySecond[second], extra.oxygen != nil || extra.counter != last else { return nil }
            last = extra.counter
            return extra
        }
    }
}

/// On disk: 8 bytes each (time u32, counter u16, on foot u8, oxygen u8 with 0 for none), little-endian, in any order.
public enum BandExtraCodec {
    public static let recordLength = 8

    public static func encode(_ extras: [BandExtra]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(extras.count * recordLength)
        for extra in extras {
            out += LittleEndian.bytes(UInt32(max(0, extra.time.timeIntervalSince1970)))
            out += LittleEndian.bytes(extra.counter)
            out.append(extra.isMovingOnFoot ? 1 : 0)
            out.append(extra.oxygen ?? 0)
        }
        return out
    }

    public static func decode(_ bytes: [UInt8]) -> [BandExtra] {
        stride(from: 0, to: bytes.count - recordLength + 1, by: recordLength).compactMap { start in
            guard let seconds = bytes.uint32LE(at: start), let counter = bytes.uint16LE(at: start + 4) else { return nil }
            return BandExtra(time: Date(timeIntervalSince1970: TimeInterval(seconds)), counter: counter,
                             isMovingOnFoot: bytes[start + 6] == 1, oxygen: bytes[start + 7] == 0 ? nil : bytes[start + 7])
        }
    }
}

/// Steps the iPhone missed, because it was in a bag or a locker while you walked or played.
///
/// The band's counter isn't exactly one per step, and it's different for everyone. So Umbra first compares it with your
/// iPhone, in hours when both counted. Until there are enough of those, only the iPhone counts.
public enum BandSteps {
    /// One hour of a day, counted by both.
    public struct Hour: Codable, Equatable, Sendable {
        public var phone: Int
        public var band: Int

        public init(phone: Int, band: Int) {
            self.phone = phone
            self.band = band
        }
    }

    /// Hours with fewer counts than this aren't worth asking the iPhone about.
    public static let worthAsking = 100
    /// To compare: both counted a real walk in that hour.
    static let comparable = 500
    static let hoursNeeded = 5
    /// Nobody takes more than 4 steps a second. Faster means the counter started over.
    static let mostPerSecond = 4.0
    static let biggestJump = 512
    /// Counts per step. Outside this, the counter isn't counting steps.
    static let believable = 0.5...3.0

    /// The band's counts per hour from `start`. Only while it says you were on foot. `extras` oldest first.
    public static func hours(_ extras: [BandExtra], from start: Date, to end: Date) -> [Int] {
        let count = max(0, Int((end.timeIntervalSince(start) / 3600).rounded(.up)))
        var result = [Int](repeating: 0, count: count)
        for (before, now) in zip(extras, extras.dropFirst()) where now.isMovingOnFoot && now.time >= start && now.time < end {
            // The counter starts over after 65 535, so subtract the way it counts.
            let counts = Int(now.counter &- before.counter)
            let seconds = now.time.timeIntervalSince(before.time)
            guard counts > 0, counts < biggestJump, Double(counts) <= seconds * mostPerSecond else { continue }
            result[min(count - 1, Int(now.time.timeIntervalSince(start) / 3600))] += counts
        }
        return result
    }

    /// How many counts of the band make one step of yours, or nil while there's too little to compare.
    /// The middle one, so an hour with the iPhone on the table doesn't matter.
    public static func countsPerStep(_ hours: [Hour]) -> Double? {
        let ratios = hours.filter { $0.phone >= comparable && $0.band >= comparable }.map { Double($0.band) / Double($0.phone) }
        guard ratios.count >= hoursNeeded, let middle = Statistics.percentile(ratios, 0.5), believable.contains(middle) else { return nil }
        // In steps of 0.05: otherwise the whole week would change a little after every walk.
        return (middle * 20).rounded() / 20
    }

    /// The iPhone's steps, plus the ones it clearly missed.
    public static func total(phone: Int, hours: [Hour], countsPerStep: Double?) -> Int {
        guard let countsPerStep, countsPerStep > 0 else { return phone }
        return hours.reduce(phone) { sum, hour in
            let missed = (Double(hour.band) / countsPerStep).rounded() - Double(hour.phone)
            // A small difference is only the two counting a bit differently.
            return missed >= max(100, Double(hour.phone) * 0.25) ? sum + Int(missed) : sum
        }
    }
}

/// Blood oxygen over a night, from the band's own readings.
public enum BloodOxygen {
    /// The band measures every 20 minutes: readings further apart than this belong to the next time.
    static let gap: TimeInterval = 5 * 60
    static let timesNeeded = 3

    /// The average of the night, in %. Every time it measured counts the same. nil with fewer than 3 times. `extras` oldest first.
    public static func night(_ extras: [BandExtra], from start: Date, to end: Date) -> Double? {
        var times: [[Double]] = []
        var last: Date?
        for extra in extras.between(start, end, { $0.time }) {
            guard let oxygen = extra.oxygen else { continue }
            if let last, extra.time.timeIntervalSince(last) <= gap {
                times[times.count - 1].append(Double(oxygen))
            } else {
                times.append([Double(oxygen)])
            }
            last = extra.time
        }
        guard times.count >= timesNeeded, let mean = Statistics.mean(times.compactMap { Statistics.percentile($0, 0.5) }) else { return nil }
        return (mean * 10).rounded() / 10
    }
}
